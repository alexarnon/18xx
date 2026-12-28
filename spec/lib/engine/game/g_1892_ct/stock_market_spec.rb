# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }

  describe 'stock market' do
    let(:corporation) { double(share_price: double(price: 100)) }
    let(:step) { Engine::Game::G1892CT::Step::Dividend.new(game, game.round) }

    it 'moves left on no revenue or a withhold' do
      expect(step.share_price_change(corporation, 0)).to eq(share_direction: :left, share_times: 1)
    end

    it 'does not move on dividends below the market value' do
      expect(step.share_price_change(corporation, 99)).to eq({})
    end

    it 'moves right once on dividends of at least the market value and below twice it' do
      [100, 199].each do |dividends|
        expect(step.share_price_change(corporation, dividends)).to eq(share_direction: :right, share_times: 1)
      end
    end

    it 'moves right twice on dividends of at least twice the market value' do
      [200, 500].each do |dividends|
        expect(step.share_price_change(corporation, dividends)).to eq(share_direction: :right, share_times: 2)
      end
    end

    it 'lets a player hold 100% of a corporation' do
      expect(game.corporations.map(&:max_ownership_percent).uniq).to eq([100])
      expect(game.corporations.first.holding_ok?(game.players.first, 100)).to be(true)
    end

    it 'has an unlimited bank' do
      expect(game.unlimited_bank?).to be(true)
      game.bank.spend(1_000_000, game.players.first)

      expect(game.exception).to be_nil
      expect(game.bank.broken?).to be(false)
    end
  end

  describe 'investor dividends' do
    let(:enr) { game.corporation_by_id('ENR') }
    let(:investor) { game.investor_company(enr) }
    let(:step) { Engine::Game::G1892CT::Step::Dividend.new(game, game.round) }
    let(:owner) { game.players.last }

    def give_investor(entity)
      game.bank.companies.delete(investor)
      investor.owner = entity
      entity.companies << investor
    end

    before do
      pass_all
      start_in_stock_round(enr, investor_shares: 1)
    end

    it 'pays the owner 50% of the dividends on the Investor shares, rounded down to 10' do
      give_investor(owner)

      expect { step.payout_shares(enr, 390) }.to change(owner, :cash).by(10)
      expect(game.log.last.message).to eq("#{owner.name} receives 10 L from #{investor.name} (50% of 39 L)")
    end

    it 'pays the owner nothing when 50% of the Investor dividends is below 10' do
      give_investor(owner)

      expect { step.payout_shares(enr, 190) }.not_to change(owner, :cash)
    end

    it 'pays a corporation that owns the Investor into its treasury' do
      buyer = game.corporation_by_id('JVR')
      give_investor(buyer)

      expect { step.payout_shares(enr, 400) }.to change(buyer, :cash).by(20)
    end

    it 'pays nothing while the Investor is in the Bank Pool' do
      step.payout_shares(enr, 100)

      expect(investor.owner).to eq(game.bank)
      expect(messages.grep(/from #{Regexp.escape(investor.name)}/)).to be_empty
    end
  end

  describe 'multiple buy zone' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:president) { game.current_entity }

    def step
      game.round.active_step
    end

    def next_share
      game.available_treasury_shares(corporation).first
    end

    def can_buy_next_share?(entity)
      step.can_buy?(entity, next_share.to_bundle)
    end

    def buy_next_share
      share = next_share
      game.process_action(Engine::Action::BuyShares.new(game.current_entity, shares: share, share_price: share.price))
    end

    def pass
      game.process_action(Engine::Action::Pass.new(game.current_entity))
    end

    before do
      pass_all
      game.players.each { |p| game.bank.spend(500, p) }
      president
      start_in_stock_round(corporation)
      game.stock_market.move(corporation, [6, 0], force: true)
    end

    def other_player_turns
      game.players.size - 1
    end

    it 'lets other players buy only one share per turn' do
      other = game.current_entity
      expect(other).not_to eq(president)
      buy_next_share

      expect(game.current_entity).not_to eq(other)
    end

    it 'lets the president buy two shares per turn' do
      other_player_turns.times { pass }
      expect(game.current_entity).to eq(president)

      buy_next_share
      expect(game.current_entity).to eq(president)
      expect(can_buy_next_share?(president)).to be(true)

      buy_next_share
      expect(game.current_entity).not_to eq(president)
    end

    it 'moves up twice on sell out in the multiple buy zone' do
      game.sold_out_stock_movement(corporation)

      expect(corporation.share_price.coordinates).to eq([4, 0])
    end

    it 'moves up once on sell out outside the multiple buy zone' do
      game.stock_market.move(corporation, [3, 3], force: true)
      game.sold_out_stock_movement(corporation)

      expect(corporation.share_price.coordinates).to eq([2, 3])
    end

    it 'logs the sell out' do
      game.sold_out_stock_movement(corporation)

      expect(messages).to include("#{corporation.name} is sold out and moves up 2 times")
    end
  end

  describe 'treasury share price' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:bio) { game.bio }

    def treasury_share
      game.available_treasury_shares(corporation).first
    end

    def buy(share)
      game.process_action(Engine::Action::BuyShares.new(game.current_entity, shares: share, share_price: share.price))
      raise game.exception if game.exception
    end

    def cmv
      corporation.share_price.price
    end

    before do
      pass_all
      game.players.each { |player| game.bank.spend(500, player) }
      start_in_stock_round(corporation)
    end

    it 'prices treasury shares at the par price when the corporation starts' do
      expect(cmv).to eq(67)
      expect(treasury_share.price).to eq(67)
    end

    { 'rose' => :move_right, 'fell' => :move_left }.each do |change, move|
      it "charges the buyer the CMV for a treasury share after the CMV #{change}, paid to the corporation" do
        game.stock_market.send(move, corporation)
        expect(cmv).not_to eq(67)
        buyer = game.current_entity
        buyer_cash = buyer.cash
        corporation_cash = corporation.cash

        expect(treasury_share.price).to eq(cmv)
        buy(treasury_share)

        expect(buyer.cash).to eq(buyer_cash - cmv)
        expect(corporation.cash).to eq(corporation_cash + cmv)
        expect(messages.last).to include(game.format_currency(cmv))
      end
    end

    it 'prices treasury and Bank Pool shares alike as the CMV moves' do
      game.share_pool.transfer_shares(treasury_share.to_bundle, game.share_pool)
      pool_share = game.share_pool.shares_of(corporation).first

      %i[move_right move_right move_left move_left move_left].each do |move|
        game.stock_market.send(move, corporation)
        expect([treasury_share.price, pool_share.price]).to eq([cmv, cmv])
      end
    end

    it 'shows the CMV as the Treasury price on the corporation card' do
      game.stock_market.move_right(corporation)

      expect(corporation.par_price).to eq(corporation.share_price)
      expect(corporation.par_price.price).not_to eq(67)
    end

    it 'charges a president buying two treasury shares in the grey zone the CMV for each' do
      game.stock_market.move(corporation, [6, 0], force: true)
      president = corporation.owner
      game.process_action(Engine::Action::Pass.new(game.current_entity)) until game.current_entity == president
      cash = president.cash
      corporation_cash = corporation.cash

      2.times { buy(treasury_share) }

      expect(cmv).not_to eq(67)
      expect(president.cash).to eq(cash - (2 * cmv))
      expect(corporation.cash).to eq(corporation_cash + (2 * cmv))
    end

    it 'places reserved shares in the Bank Pool at the CMV' do
      game.stock_market.move_right(corporation)
      corporation_cash = corporation.cash

      game.release_reserved_shares!(corporation)

      expect(corporation.cash).to eq(corporation_cash + (2 * cmv))
    end

    it 'prices BIO treasury shares at the BIO CMV' do
      game.stock_market.move_right(bio)
      game.stock_market.move_right(bio)

      expect(bio.shares_of(bio).first.price).to eq(bio.share_price.price)
      expect(bio.share_price.price).not_to eq(90)
    end
  end

  describe 'corporation availability' do
    def parrable_syms
      game.corporations.select { |corporation| game.can_par?(corporation, game.players.first) }.map(&:id)
    end

    {
      'A' => %w[ENR DHR JJR],
      'B' => %w[ENR DHR JJR ER TSL],
      'D' => %w[ENR DHR JJR ER TSL HJZ JVR],
      'G' => %w[ENR DHR JJR ER TSL HJZ JVR PR],
    }.each do |phase, syms|
      it "makes #{syms.join(', ')} available to start in phase #{phase}" do
        advance_to_phase(phase)

        expect(parrable_syms).to match_array(syms)
      end
    end

    it 'does not allow starting a corporation twice' do
      pass_all
      game.players.each { |p| game.bank.spend(500, p) }
      start_in_stock_round(game.corporation_by_id('ENR'))

      expect(parrable_syms).not_to include('ENR')
    end

    it 'rejects starting a corporation before its phase' do
      pass_all
      action = Engine::Action::Bid.new(game.current_entity, corporation: game.corporation_by_id('ER'), price: 200)

      game.process_action(action)

      expect(game.exception).to be_a(Engine::GameError)
    end
  end

  describe 'BIO' do
    let(:bio) { game.bio }
    let(:player) { game.players.first }

    def buy_bio_share
      share = bio.shares_of(bio).first
      game.process_action(Engine::Action::BuyShares.new(game.current_entity, shares: share, share_price: share.price))
    end

    def give_bio_shares(count)
      game.share_pool.transfer_shares(Engine::ShareBundle.new(bio.shares_of(bio).first(count)), player,
                                      allow_president_change: false)
    end

    def sell_bio_shares(count)
      bundle = game.sellable_bundles(player, bio).find { |b| b.num_shares == count }
      game.process_action(Engine::Action::SellShares.new(
        player, shares: bundle.shares, share_price: bundle.price_per_share, percent: bundle.percent
      ))
    end

    def advance_to_next_stock_round
      pass_until_round(Engine::Game::G1892CT::Round::Loan)
      pass_until_round(Engine::Round::Stock)
    end

    it 'is shown apart from the railways in the stock round, with its shares buyable' do
      pass_until_round(Engine::Round::Stock)
      step = game.round.active_step

      expect(game.round).to be_a(Engine::Game::G1892CT::Round::Stock)
      expect(game.corporation_available?(bio)).to be(true)
      expect(step.visible_corporations).not_to include(bio)
      expect(step.visible_corporations).to include(game.corporation_by_id('ENR'))
      expect(step.can_buy?(game.current_entity, bio.shares_of(bio).first.to_bundle)).to be(true)
    end

    before { pass_all }

    it 'starts on the top row at 90 with its 10 shares in its treasury and no map presence' do
      expect(bio.share_price.coordinates).to eq([0, 0])
      expect(bio.share_price.price).to eq(90)
      expect(bio.num_treasury_shares).to eq(10)
      expect(bio.tokens).to be_empty
      expect(bio.owner).to be_nil
      expect(bio.floated?).to be(false)
      expect(game.companies.map(&:sym)).not_to include('INV-BIO')
    end

    it 'sells treasury shares at CMV to the bank without a president' do
      buyer = game.current_entity
      cash = buyer.cash

      buy_bio_share

      expect(game.exception).to be_nil
      expect(buyer.cash).to eq(cash - 90)
      expect(buyer.percent_of(bio)).to eq(10)
      expect(bio.cash).to eq(0)
      expect(bio.owner).to be_nil
      expect(game.log.last.message).to eq("#{buyer.name} buys a 10% share of BIO from the Treasury for 90 L")
    end

    it 'cannot be auctioned' do
      give_bio_shares(7)

      expect(game.auctionable_presidents_share?(bio)).to be(false)
      expect(game.auctionable_share?(bio, game.players.last)).to be(false)
    end

    it 'takes sold shares back into its treasury at CMV, beyond the pool limit, moving down once per share' do
      give_bio_shares(7)
      advance_to_next_stock_round
      pass_turn until game.current_entity == player
      cash = player.cash
      share_price = bio.share_price
      proceeds = share_price.price * 7

      sell_bio_shares(7)

      expect(game.exception).to be_nil
      expect(player.cash).to eq(cash + proceeds)
      expect(bio.num_treasury_shares).to eq(10)
      expect(game.share_pool.percent_of(bio)).to eq(0)
      expect(bio.share_price.coordinates).to eq([share_price.coordinates[0] + 7, share_price.coordinates[1]])
      expect(bio.par_price).to eq(bio.share_price)
      expect(bio.owner).to be_nil
      expect(messages.last(2))
        .to eq(["#{player.name} sells 70% of BIO to the Treasury and receives #{game.format_currency(proceeds)}",
                "BIO's share price moves down from #{game.format_currency(share_price.price)} to "\
                "#{game.format_currency(bio.share_price.price)}"])
    end

    {
      'right twice on revenue of at least twice its CMV' => [[0, 0], 180, [0, 2]],
      'right once on revenue of at least its CMV' => [[0, 2], 109, [0, 3]],
      'nowhere on revenue of at least half its CMV' => [[0, 3], 58, [0, 3]],
      'left on revenue below half its CMV' => [[0, 3], 57, [0, 2]],
      'down from the top-left corner' => [[0, 0], 0, [1, 0]],
      'up from the right end of a row' => [[1, 13], 10_000, [0, 13]],
      'nowhere from the top-right corner' => [[0, 13], 10_000, [0, 13]],
      'right once along a middle row' => [[3, 5], 100, [3, 6]],
      'right twice along a middle row' => [[3, 5], 200, [3, 7]],
      'nowhere along a middle row' => [[3, 5], 50, [3, 5]],
      'left along a middle row' => [[3, 5], 49, [3, 4]],
      'down from the left edge of a middle row' => [[5, 0], 0, [6, 0]],
      'left along the bottom row' => [[10, 2], 0, [10, 1]],
      'nowhere from the bottom-left corner' => [[10, 0], 0, [10, 0]],
      'up from the right end of the bottom row' => [[10, 4], 50, [9, 4]],
      'right, then up at the end of the bottom row' => [[10, 3], 80, [9, 4]],
    }.each do |movement, (start, revenue, coordinates)|
      it "moves #{movement}" do
        game.stock_market.move(bio, start)
        game.move_bio!(revenue)

        expect(bio.share_price.coordinates).to eq(coordinates)
      end
    end

    it 'keeps its par price at its share price and logs each move' do
      game.stock_market.move(bio, [3, 5])
      game.move_bio!(49)

      expect(bio.par_price).to eq(bio.share_price)
      expect(game.log.last.message).to eq("BIO's share price moves left from 100 L to 93 L")
    end

    it 'rises once when sold out, and twice in the grey zone' do
      give_bio_shares(10)
      game.stock_market.move(bio, [3, 5])
      game.move_sold_out_corporations!
      expect(bio.share_price.coordinates).to eq([2, 5])
      expect(bio.par_price).to eq(bio.share_price)

      game.stock_market.move(bio, [7, 1])
      game.move_sold_out_corporations!
      expect(bio.share_price.coordinates).to eq([5, 1])
      expect(messages).to include('BIO is sold out and moves up 2 times')
    end

    it 'does not rise while shares remain in its treasury' do
      give_bio_shares(9)
      game.move_sold_out_corporations!

      expect(bio.share_price.coordinates).to eq([0, 0])
    end

    it 'does not count towards the cert limit in the grey zone' do
      give_bio_shares(3)
      certs = game.num_certs(player)

      game.stock_market.move(bio, [7, 1])

      expect(game.num_certs(player)).to eq(certs - 3)
    end

    it 'sells only one share per turn in the grey zone' do
      game.stock_market.move(bio, [7, 1])
      buyer = game.current_entity

      buy_bio_share

      expect(game.exception).to be_nil
      expect(game.current_entity).not_to eq(buyer)
    end
  end

  describe 'sold out check' do
    let(:corporation) { game.corporation_by_id('ENR') }

    before do
      pass_all
      game.players.each { |player| game.bank.spend(500, player) }
      start_in_stock_round(corporation)
      buyable = corporation.shares_of(corporation).select(&:buyable)
      game.share_pool.transfer_shares(Engine::ShareBundle.new(buyable), corporation.owner)
    end

    def finish_stock_round
      pass_turn while game.round.is_a?(Engine::Round::Stock)
    end

    it 'moves a sold out corporation up on the transition to the operating rounds' do
      finish_stock_round
      messages = game.log.map(&:message)

      expect(corporation.share_price.price).to eq(75)
      expect(messages.index('ENR is sold out and moves up once'))
        .to be > messages.index('No items were auctioned in the Auction Round => Operating Rounds')
    end

    it 'skips the check when the stock round loops back to the loan round' do
      company = game.buyable_bank_owned_companies.first
      game.process_action(Engine::Action::Bid.new(game.current_entity, company: company, price: company.value))
      finish_stock_round
      pass_until_round(Engine::Game::G1892CT::Round::Loan)

      expect(game.sold_out?(corporation)).to be(true)
      expect(corporation.share_price.price).to eq(67)
      expect(messages).not_to include('ENR is sold out and moves up once')
    end
  end
end

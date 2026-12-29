# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }

  describe 'auctions' do
    let(:enr) { game.corporation_by_id('ENR') }
    let(:atco) { game.company_by_id('ATCo') }

    def step
      game.round.active_step
    end

    def bid(target, price)
      key = target.company? ? :company : :corporation
      game.process_action(Engine::Action::Bid.new(game.current_entity, key => target, :price => price))
    end

    before { pass_all }

    it 'shows committed cash on the player cards throughout the stock round, leaving the auction round to the core' do
      expect(game.show_committed_cash?).to be(true)

      bid(enr, 170)
      %w[ATCo CTCo PhSN].each { |sym| bid(game.company_by_id(sym), game.company_by_id(sym).value) }

      expect(step.current_actions).not_to include('bid')
      expect(game.show_committed_cash?).to be(true)

      pass_until_round(Engine::Game::G1892CT::Round::Auction)
      expect(game.show_committed_cash?).to be(false)
      expect(step.auctioneer?).to be(true)
    end

    it 'replaces par and private purchases in the stock round with auction placement' do
      entity = game.current_entity
      buyable = game.corporations.select { |c| step.can_buy?(entity, c.shares_of(c).first.to_bundle) }

      expect(step.actions(entity)).to eq(%w[buy_shares bid pass])
      expect(buyable).to eq([game.bio])
    end

    it 'requires initial bids of at least face value, twice the lowest par and 150% of CMV rounded up' do
      expect(game.min_auction_bid(atco)).to eq(50)
      expect(game.min_auction_bid(enr)).to eq(135)

      start_in_stock_round(enr)
      expect(game.min_auction_bid(enr)).to eq(105)
    end

    it 'places an item in a slot with its initial bid, without transferring ownership' do
      player = game.current_entity
      bid(atco, 55)

      expect(game.exception).to be_nil
      expect(game.auction_items.map(&:name)).to eq([atco.name])
      expect(game.auction_items.first.price).to eq(55)
      expect(atco.owner).to eq(game.bank)
      expect(player.cash).to eq(200)
      expect(game.available_cash(player)).to eq(145)
    end

    it 'shows the bid, slot and bidder on auctioned corporations and privates' do
      first = game.current_entity
      bid(enr, 170)
      second = game.current_entity
      bid(atco, 50)

      expect(game.status_str(enr)).to eq("Bid: 170 L #1 (#{first.name})")
      expect(game.company_status_str(atco)).to eq("Bid: 50 L #2 (#{second.name})")
      expect(game.status_str(game.corporation_by_id('DHR'))).to be_nil
    end

    it 'reports committed cash to the player view' do
      player = game.current_entity
      bid(atco, 55)

      expect(step.committed_cash(player, false)).to eq(55)
      expect(step.committed_cash(game.current_entity)).to eq(0)
    end

    it 'rejects an initial bid below the minimum' do
      bid(enr, 130)

      expect(game.exception).to be_a(Engine::GameError)
    end

    it 'rejects an initial bid that is not a multiple of 5' do
      bid(enr, 137)

      expect(game.exception).to be_a(Engine::GameError)
      expect(game.auction_items).to be_empty
    end

    it 'rounds minimum bids up to a multiple of 5' do
      expect(game.round_up_to_bid_multiple(100.5)).to eq(105)
      expect(game.round_up_to_bid_multiple(135)).to eq(135)
    end

    it 'rejects an initial bid above the cash not already committed' do
      game.bank.spend(100, game.players.first)
      bid(enr, 250)
      game.players.size.times { pass_turn }
      bid(atco, 55)

      expect(game.exception).to be_a(Engine::GameError)
    end

    it 'allows one placement per turn' do
      player = game.current_entity
      game.bank.spend(500, player)
      bid(atco, 50)

      expect(game.current_entity).not_to eq(player)
    end

    it 'has four auction slots, leaving only share purchases once they are full' do
      game.players.each { |p| game.bank.spend(500, p) }
      targets = [atco, game.company_by_id('CTCo'), game.company_by_id('PhSN'), enr]
      targets.first(3).each { |target| bid(target, game.min_auction_bid(target)) }

      expect(game.auction_items.size).to eq(3)
      expect(game.auction_slot_free?).to be(true)

      bid(targets.last, game.min_auction_bid(targets.last))

      expect(game.exception).to be_nil
      expect(step.actions(game.current_entity)).to eq(%w[buy_shares pass])

      pass_until_round(Engine::Game::G1892CT::Round::Auction)

      pass_bidding
      expect(messages.grep(/ wins /).size).to eq(4)
    end

    it 'places an over-60% share of another player' do
      start_in_stock_round(enr)
      seller = enr.owner
      game.available_treasury_shares(enr).first(5).each do |share|
        game.share_pool.transfer_shares(share.to_bundle, seller)
      end
      buyer = game.players.find { |p| p != seller }
      game.round.goto_entity!(buyer) while game.current_entity != buyer

      expect(step.can_bid_share?(seller, enr)).to be(false)
      bid(enr, 105)

      item = game.auction_items.first
      expect(item.name).to eq("ENR 10% Share from #{seller.name}")
      expect(item.seller).to eq(seller)
    end

    describe 'auction round' do
      it 'sells a private to the winner, paying the bank' do
        player = game.current_entity
        bid(atco, 55)
        pass_until_round(Engine::Game::G1892CT::Round::Loan)

        expect(atco.owner).to eq(player)
        expect(player.cash).to eq(200 - 55)
        expect(game.auction_items).to be_empty
      end

      it 'sells an over-60% share to the winner, paying the seller' do
        start_in_stock_round(enr)
        seller = enr.owner
        game.available_treasury_shares(enr).first(5).each { |share| game.share_pool.transfer_shares(share.to_bundle, seller) }
        buyer = game.players.find { |p| p != seller }
        game.round.goto_entity!(buyer) while game.current_entity != buyer
        bid(enr, 105)
        seller_cash = seller.cash
        game.close_auctions!

        expect(buyer.percent_of(enr)).to eq(10)
        expect(seller.percent_of(enr)).to eq(60)
        expect(seller.cash).to eq(seller_cash + 105)
        expect(buyer.cash).to eq(95)
      end

      describe 'bidding' do
        let(:player_a) { game.player_by_id('a') }
        let(:player_b) { game.player_by_id('b') }
        let(:player_c) { game.player_by_id('c') }

        def enter_auction_round
          bid(atco, 50)
          pass_until_round(Engine::Game::G1892CT::Round::Auction)
        end

        it 'starts with the priority deal, which the auction round does not change' do
          enter_auction_round

          expect(step).to be_a(Engine::Game::G1892CT::Step::AuctionBid)
          expect(game.current_entity).to eq(player_b)
          expect(game.players.first).to eq(player_b)

          bid(atco, 55)
          pass_bidding

          expect(game.players.first).to eq(player_b)
        end

        it 'overbids an item, releasing the outbid player cash' do
          enter_auction_round
          expect(game.available_cash(player_a)).to eq(150)

          bid(atco, 55)

          expect(game.exception).to be_nil
          expect(game.auction_items.first.high_bidder).to eq(player_b)
          expect(game.available_cash(player_a)).to eq(200)
          expect(game.available_cash(player_b)).to eq(145)
          expect(messages)
            .to include('b bids 55 L on Alexandria Tramway Company in auction slot 1, outbidding a')
          expect(game.current_entity).to eq(player_c)
        end

        it 'does not let the high bidder bid on the same item' do
          enter_auction_round
          2.times { pass_turn }

          expect(game.current_entity).to eq(player_a)
          expect(step.can_bid_item?(player_a, game.auction_items.first)).to be(false)

          bid(atco, 55)
          expect(game.exception).to be_a(Engine::GameError)
        end

        {
          50 => 'Bid must be at least 55 L',
          57 => 'Bids must be multiples of 5 L',
          205 => 'b cannot commit 205 L',
        }.each do |price, message|
          it "rejects a bid of #{price}" do
            enter_auction_round
            bid(atco, price)

            expect(game.exception).to be_a(Engine::GameError)
            expect(game.exception.message).to include(message)
          end
        end

        it 'resolves only after all players pass consecutively, letting passed players bid again' do
          enter_auction_round
          pass_turn
          bid(atco, 55)
          bid(atco, 60)
          bid(atco, 65)
          2.times { pass_turn }

          expect(game.round).to be_a(Engine::Game::G1892CT::Round::Auction)
          expect(game.auction_items.first.high_bidder).to eq(player_b)

          pass_turn

          expect(game.exception).to be_nil
          expect(atco.owner).to eq(player_b)
          expect(player_b.cash).to eq(200 - 65)
          expect(player_a.cash).to eq(200)
          expect(player_c.cash).to eq(200)
        end

        it 'does not let the seller of an over-60% share bid on it' do
          start_in_stock_round(enr)
          seller = enr.owner
          game.available_treasury_shares(enr).first(5).each do |share|
            game.share_pool.transfer_shares(share.to_bundle, seller)
          end
          game.round.goto_entity!(game.players.find { |p| p != seller }) while game.current_entity == seller
          bid(enr, 105)
          pass_until_round(Engine::Game::G1892CT::Round::Auction)

          expect(step.can_bid_item?(seller, game.auction_items.first)).to be(false)
        end
      end

      describe 'selling' do
        def give_treasury_shares(corporation, holder, count)
          game.available_treasury_shares(corporation).first(count).each do |share|
            game.share_pool.transfer_shares(share.to_bundle, holder)
          end
        end

        def enter_auction_round(turn: 2)
          game.instance_variable_set(:@turn, turn)
          start_in_stock_round(enr, par: 80)
          bid(atco, 50)
          pass_until_round(Engine::Game::G1892CT::Round::Auction)
          give_treasury_shares(enr, game.current_entity, 2)
          game.current_entity
        end

        def sell_one(player, corporation)
          bundle = game.sellable_bundles(player, corporation).find { |b| b.num_shares == 1 }
          game.process_action(Engine::Action::SellShares.new(
            player, shares: bundle.shares, share_price: bundle.price_per_share, percent: bundle.percent
          ))
        end

        it 'lets a player sell shares and then bid in the same turn' do
          player = enter_auction_round
          cash = player.cash

          expect(step.actions(player)).to eq(%w[bid sell_shares pass])
          expect(step.sellable_corporations(player)).to eq([enr])

          sell_one(player, enr)

          expect(game.exception).to be_nil
          expect(game.share_pool.percent_of(enr)).to eq(10)
          expect(player.cash).to eq(cash + 80)
          expect(enr.share_price.price).to eq(71)
          expect(game.current_entity).to eq(player)

          bid(atco, 55)

          expect(game.exception).to be_nil
          expect(game.current_entity).not_to eq(player)
        end

        it 'does not count a pass after a sale toward resolving the auction' do
          sell_one(enter_auction_round, enr)
          3.times { pass_turn }

          expect(game.round).to be_a(Engine::Game::G1892CT::Round::Auction)
          expect(game.auction_items).not_to be_empty

          pass_turn

          expect(game.auction_items).to be_empty
        end

        it 'does not allow sales in the first game round' do
          player = enter_auction_round(turn: 1)

          expect(step.actions(player)).to eq(%w[bid pass])
        end

        it 'does not allow sales beyond the bank pool limit' do
          player = enter_auction_round
          shares = game.available_treasury_shares(enr) + player.shares_of(enr).reject(&:president)
          shares.first(5).each { |share| game.share_pool.transfer_shares(share.to_bundle, game.share_pool) }

          expect(game.share_pool.percent_of(enr)).to eq(50)
          expect(step.actions(player)).to eq(%w[bid pass])
        end

        it 'does not let the seller of an over-60% share sell the share up for auction' do
          game.instance_variable_set(:@turn, 2)
          start_in_stock_round(enr)
          seller = enr.owner
          give_treasury_shares(enr, seller, 5)
          game.round.goto_entity!(game.players.find { |p| p != seller }) while game.current_entity == seller
          bid(enr, 105)
          pass_until_round(Engine::Game::G1892CT::Round::Auction)
          pass_turn until game.current_entity == seller

          expect(game.sellable_bundles(seller, enr).map(&:percent).max).to eq(40)
        end
      end

      it 'is shown in the title auction round view' do
        bid(enr, 170)
        pass_until_round(Engine::Game::G1892CT::Round::Auction)

        expect(game.round_view(game.round)).to eq('G1892CT::RoundView')
      end

      def win_enr_auction(price: 170)
        player = game.current_entity
        bid(enr, price)
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        pass_bidding
        player
      end

      def win_and_par(price: 170, par: 80)
        player = win_enr_auction(price: price)
        share_price = game.stock_market.par_prices.find { |p| p.price == par }
        game.process_action(Engine::Action::Par.new(player, corporation: enr, share_price: share_price))
        player
      end

      it 'lets the winner of a President share par at no more than half the winning bid, as the acting player' do
        player = win_enr_auction

        expect(step).to be_a(Engine::Game::G1892CT::Step::AuctionPar)
        expect(step.current_entity).to eq(player)
        expect(game.round.current_entity).to eq(player)
        expect(step.committed_cash(player)).to eq(170)
        expect(step.get_par_prices(player, enr).map(&:price)).to match_array([80, 67])
        expect(step.par_price_only?(enr, step.get_par_prices(player, enr).first)).to be(true)
      end

      it 'asks the President, as the acting player, for the Investor Private size after par' do
        player = win_and_par

        expect(step).to be_a(Engine::Game::G1892CT::Step::InvestorSize)
        expect(step.current_entity).to eq(player)
        expect(game.round.current_entity).to eq(player)
        expect(step.choices).to eq('0' => 'No Investor', '1' => '1 Share', '2' => '2 Shares', '3' => '3 Shares')
      end

      it 'rejects a par above half the winning bid' do
        win_enr_auction
        too_high = game.stock_market.par_prices.find { |price| price.price == 95 }
        game.process_action(Engine::Action::Par.new(step.current_entity, corporation: enr, share_price: too_high))

        expect(game.exception).to be_a(Engine::GameError)
      end

      def choose_investor(num_shares)
        game.process_action(Engine::Action::Choose.new(game.current_entity, choice: num_shares.to_s))
      end

      let(:investor) { game.company_by_id('INV-ENR') }

      it 'starts the corporation with the winning bid in its treasury' do
        player = win_and_par

        expect(game.exception).to be_nil
        expect(enr.ipoed).to be(true)
        expect(enr.owner).to eq(player)
        expect(enr.share_price.price).to eq(80)
        expect(enr.cash).to eq(170)
        expect(player.cash).to eq(30)
        expect(player.percent_of(enr)).to eq(20)
      end

      it 'starts the corporation without an Investor Private in the Black phase' do
        advance_to_phase('F')
        win_and_par

        expect(game.exception).to be_nil
        expect(game.pending_investor_corporation).to be_nil
        expect(step).not_to be_a(Engine::Game::G1892CT::Step::InvestorSize)
        expect(investor.owner).to be_nil
        expect(enr.percent_of(enr)).to eq(80)
        expect(messages).to include('WWI: ENR starts without an Investor Private')
      end

      it 'starts the corporation without an Investor Private when the Grey phase started in the same Game Round' do
        advance_to_phase('G')
        win_and_par

        expect(game.wwi?).to be(true)
        expect(game.pending_investor_corporation).to be_nil
        expect(step).not_to be_a(Engine::Game::G1892CT::Step::InvestorSize)
        expect(messages).to include('WWI: ENR starts without an Investor Private')
      end

      it 'asks for the Investor Private size again once the Grey phase ends the war' do
        advance_to_phase('F')
        game.instance_variable_set(:@turn, 2)
        advance_to_phase('G')
        win_and_par

        expect(game.wwi?).to be(false)
        expect(step).to be_a(Engine::Game::G1892CT::Step::InvestorSize)
      end

      it 'continues without an Investor Private' do
        win_and_par
        choose_investor(0)

        expect(game.exception).to be_nil
        expect(investor.owner).to be_nil
        expect(enr.cash).to eq(170)
        expect(enr.percent_of(enr)).to eq(80)
        expect(game.round).not_to be_a(Engine::Game::G1892CT::Round::Auction)
      end

      it 'starts the Investor Private in the Bank Pool with treasury shares, paying par per share' do
        win_and_par
        choose_investor(3)

        expect(game.exception).to be_nil
        expect(investor.owner).to eq(game.bank)
        expect(investor.percent_of(enr)).to eq(30)
        expect(investor.value).to eq(240)
        expect(enr.percent_of(enr)).to eq(50)
        expect(enr.cash).to eq(170 + 240)
        expect(game.round).not_to be_a(Engine::Game::G1892CT::Round::Auction)
      end

      it 'floats the corporation with the President\'s Share alone when its auction is won' do
        win_and_par

        messages = game.log.map(&:message)
        president = messages.index { |message| message.include?('becomes the president of ENR; ENR receives') }
        expect(enr.floated?).to be(true)
        expect(enr.percent_of(enr)).to eq(80)
        expect(messages[president + 1]).to eq('ENR floats')
      end

      it 'does not float the corporation again when the Investor Private starts' do
        win_and_par
        choose_investor(3)

        expect(messages.count('ENR floats')).to eq(1)
      end

      it 'lets a player win the bank-owned Investor Private at auction, with its shares' do
        win_and_par
        choose_investor(2)
        pass_until_round(Engine::Round::Stock)
        player = game.current_entity

        expect(step.can_bid_company?(player, investor)).to be(true)
        place_company('INV-ENR')
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        pass_bidding

        expect(game.exception).to be_nil
        expect(investor.owner).to eq(player)
        expect(investor.percent_of(enr)).to eq(20)
        expect(messages).to include("#{player.name} wins #{investor.name} for #{game.format_currency(160)}")
      end

      it 'does not offer an Investor Private before its corporation starts it' do
        win_and_par
        choose_investor(0)
        pass_until_round(Engine::Round::Stock)

        expect(step.can_bid_company?(game.current_entity, investor)).to be(false)
      end

      it 'rejects an invalid Investor Private size' do
        win_and_par
        choose_investor(4)

        expect(game.exception).to be_a(Engine::GameError)
      end
    end
  end
end

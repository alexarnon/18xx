# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }

  it 'preselects Single Loan Round, Nationalization removes trains, Allow resignation and Fixed Prime Rate' do
    defaults = described_class::OPTIONAL_RULES.select { |rule| rule[:default] }.map { |rule| rule[:sym] }

    expect(defaults).to eq(%i[single_loan_round nationalization_removes_trains allow_resignation fix_prime_rate])
  end

  describe 'round sequence' do
    it 'starts with a loan round in player order' do
      expect(game.round).to be_a(Engine::Game::G1892CT::Round::Loan)

      game.players.each do |player|
        expect(game.current_entity).to eq(player)
        expect(game.round.active_step.actions(player)).to eq(%w[choose pass])
        game.process_action(Engine::Action::Pass.new(player))
      end

      expect(game.round).to be_a(Engine::Round::Stock)
    end

    it 'supports two players with 300 L each and a certificate limit of 24' do
      two_player_game = described_class.new(%w[a b], seed: 1)

      expect(two_player_game.players.map(&:cash)).to eq([300, 300])
      expect(two_player_game.cert_limit).to eq(24)

      turn = two_player_game.turn
      until two_player_game.turn > turn
        two_player_game.process_action(Engine::Action::Pass.new(two_player_game.current_entity))
        raise two_player_game.exception if two_player_game.exception
      end

      expect(two_player_game.round).to be_a(Engine::Game::G1892CT::Round::Loan)
    end

    it 'loops back to the loan round after an auction round in which items were auctioned' do
      pass_all
      place_company('ATCo')
      pass_until_round(Engine::Game::G1892CT::Round::Loan)

      messages = game.log.map(&:message)
      auction_round = messages.index('-- Auction Round 1.1 --')
      expect(messages[auction_round - 1]).to eq('b has priority deal')
      expect(messages[auction_round + 1, 3]).to eq(['b passes', 'c passes', 'a passes'])
      expect(messages[auction_round + 4]).to eq('a wins Alexandria Tramway Company for 50 L')
      expect(messages[auction_round + 5])
        .to eq('Items were auctioned in the Auction Round => Loan Round')
      expect(messages[auction_round + 6]).to eq('-- Loan Round 1.2 --')
      expect(game.turn).to eq(1)
    end

    context 'with the Single Loan Round before SR+AR loop variant' do
      let(:game) { described_class.new(%w[a b c], seed: 1, optional_rules: [:single_loan_round]) }

      it 'loops back to the stock round after an auction round in which items were auctioned' do
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        pass_until_round(Engine::Round::Stock)

        messages = game.log.map(&:message)
        auctioned = messages.index('Items were auctioned in the Auction Round => Stock Round')
        expect(messages[auctioned + 1]).to eq('-- Stock Round 1.2 --')
        expect(messages.count { |message| message.start_with?('-- Loan Round') }).to eq(1)
      end
    end

    it 'runs the operating rounds after an auction round with no items' do
      pass_all
      place_company('ATCo')
      pass_until_round(Engine::Game::G1892CT::Round::Loan)
      pass_turn until game.turn == 2

      messages = game.log.map(&:message)
      auction_round = messages.index('-- Auction Round 1.2 --')
      expect(messages.index('-- Auction Round 1.1 --')).to be < auction_round
      expect(messages[auction_round + 1])
        .to eq('No items were auctioned in the Auction Round => Operating Rounds')
      expect(messages[auction_round + 2]).to eq('-- Operating Round 1.1 (of 2) --')
    end

    it 'runs a bank round after the operating rounds, then a loan round starting with the priority deal' do
      pass_all
      place_company('ATCo')
      pass_until_round(Engine::Game::G1892CT::Round::Loan)
      pass_turn until game.turn == 2

      messages = game.log.map(&:message)
      bank_round = messages.index('-- Bank Round 1 --')
      expect(messages.index('-- Operating Round 1.2 (of 2) --')).to be < bank_round
      expect(messages[bank_round + 1]).to eq('BIO collected 0 L interest and pays a dividend of 0 L (0 L per share)')
      expect(messages[bank_round + 2]).to eq("BIO's share price moves down from 90 L to 82 L")
      expect(messages[bank_round + 3]).to eq('-- Loan Round 2.1 --')
      expect(game.players.first.history.map(&:round_name)).to include('BR')
      expect(round_name).to eq('Loan')
      expect(game.turn).to eq(2)
      expect(game.current_entity.name).to eq('b')
    end

    describe 'round numbers' do
      def round_headers
        messages.grep(/\A-- \w+ Round /)
      end

      it 'numbers the Loan, Stock and Auction Rounds by Game Round and repetition' do
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)
        pass_turn until game.turn == 2

        expect(round_headers).to eq([
          '-- Loan Round 1.1 --', '-- Stock Round 1.1 --', '-- Auction Round 1.1 --',
          '-- Loan Round 1.2 --', '-- Stock Round 1.2 --', '-- Auction Round 1.2 --',
          '-- Operating Round 1.1 (of 2) --', '-- Operating Round 1.2 (of 2) --',
          '-- Bank Round 1 --', '-- Loan Round 2.1 --'
        ])
        expect(game.round_description('Loan')).to eq('Loan Round 2.1')
      end

      it 'labels the player value history with the same round numbers' do
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)
        pass_turn until game.turn == 2

        expect(game.players.first.history.map(&:round))
          .to include('LR 1.1', 'SR 1.1', 'AR 1.1', 'LR 1.2', 'SR 1.2', 'AR 1.2', 'OR 1.2', 'BR 1')
      end

      context 'with the Single Loan Round before SR+AR loop variant' do
        let(:game) { described_class.new(%w[a b c], seed: 1, optional_rules: [:single_loan_round]) }

        it 'counts the Stock and Auction Rounds separately from the single Loan Round' do
          pass_all
          place_company('ATCo')
          pass_turn until game.turn == 2

          expect(round_headers.first(6)).to eq([
            '-- Loan Round 1.1 --', '-- Stock Round 1.1 --', '-- Auction Round 1.1 --',
            '-- Stock Round 1.2 --', '-- Auction Round 1.2 --', '-- Operating Round 1.1 (of 2) --'
          ])
        end
      end
    end

    describe 'end of game' do
      def reach_second_loan_round
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)
        pass_turn until game.turn == 2
      end

      it 'is not triggered before the I phase' do
        reach_second_loan_round
        advance_to_phase('H')
        pass_turn

        expect(game.game_ending_description).to be_nil
      end

      it 'ends after the Bank Round of the Game Round following the first I train' do
        reach_second_loan_round
        advance_to_phase('I')
        pass_turn

        expect(game.game_ending_description).to eq('First I train was purchased : Game ends after the BIO dividend of BR 3')

        until game.finished
          pass_turn
          raise game.exception if game.exception
        end

        messages = game.log.map(&:message)
        expect(messages).to include('-- Bank Round 2 --', '-- Loan Round 3.1 --', '-- Bank Round 3 --')
        expect(messages.none? { |message| message.start_with?('-- Loan Round 4.') }).to be(true)
        expect(messages.rindex('-- Bank Round 3 --')).to be > messages.rindex('-- Operating Round 3.2 (of 2) --')
        expect(game.turn).to eq(3)
        expect(game.game_end_reason).to eq(:final_phase)
        expect(game.game_ending_description).to eq('First I train was purchased')
      end
    end
  end

  describe 'operating round' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:first_build) { game.hex_by_id('B21') }

    it 'runs track, routes, trains and then redeem in each corporation turn' do
      steps = game.operating_round(1).steps.map(&:class)

      expect(steps).to include(Engine::Game::G1892CT::Step::Track, Engine::Game::G1892CT::Step::RedeemShares)
      expect(steps.index(Engine::Game::G1892CT::Step::RedeemShares)).to eq(steps.index(Engine::Game::G1892CT::Step::BuyTrain) + 1)
    end

    describe 'second build' do
      let(:step) { Engine::Game::G1892CT::Step::Track.new(game, double(laid_hexes: [first_build])) }

      it 'may be on the same hex as the first' do
        expect(step.adjacent_to_first_build?(first_build)).to be(true)
      end

      it 'may be adjacent to the first' do
        expect(step.adjacent_to_first_build?(first_build.all_neighbors.values.first)).to be(true)
      end

      it 'may not be away from the first' do
        far = game.hexes.find { |hex| hex != first_build && !first_build.all_neighbors.value?(hex) }

        expect(step.adjacent_to_first_build?(far)).to be(false)
        expect(step.available_hex(corporation, far)).to be_nil
      end

      it 'is unrestricted for the first build' do
        step = Engine::Game::G1892CT::Step::Track.new(game, double(laid_hexes: []))

        expect(step.adjacent_to_first_build?(game.hexes.last)).to be(true)
      end
    end

    describe 'redeem' do
      before do
        game.par_corporation(corporation, game.stock_market.par_prices.find { |price| price.price == 67 })
        corporation.ipoed = true
        2.times do
          share = game.available_treasury_shares(corporation).first
          game.share_pool.transfer_shares(share.to_bundle, game.share_pool)
        end
      end

      it 'offers a single share from the bank pool at CMV' do
        game.bank.spend(200, corporation)
        bundles = game.redeemable_shares(corporation)

        expect(bundles.map(&:num_shares)).to eq([1])
        expect(bundles.first.owner).to eq(game.share_pool)
        expect(bundles.first.price).to eq(67)
      end

      it 'offers nothing the corporation cannot afford' do
        game.bank.spend(66, corporation)

        expect(game.redeemable_shares(corporation)).to be_empty
      end

      it 'ends the redeem step after one share' do
        game.bank.spend(200, corporation)
        step = Engine::Game::G1892CT::Step::RedeemShares.new(game, game.round)
        allow(step).to receive(:current_entity).and_return(corporation)
        expect(step.actions(corporation)).to include('buy_shares')

        bundle = game.redeemable_shares(corporation).first
        step.process_buy_shares(Engine::Action::BuyShares.new(corporation, shares: bundle.shares, share_price: bundle.price))

        expect(step.passed?).to be(true)
        expect(game.share_pool.shares_of(corporation).size).to eq(1)
        expect(corporation.cash).to eq(133)
      end
    end

    describe 'emergency train purchase' do
      let(:president) { corporation.owner }

      def step
        game.round.active_step
      end

      def float_and_reach_buy_train
        pass_all
        advance_to_phase('B')
        game.players.each { |p| game.bank.spend(500, p) }
        start_in_stock_round(corporation)
        3.times do
          share = game.available_treasury_shares(corporation).first
          game.process_action(Engine::Action::BuyShares.new(game.current_entity, shares: share, share_price: share.price))
        end
        pass_turn until step.is_a?(Engine::Game::G1892CT::Step::BuyTrain)
        allow(game).to receive(:must_buy_train?).and_return(true)
        corporation.spend(corporation.cash, game.bank)
        president.spend(president.cash, game.bank)
      end

      def take_emergency_loan
        game.process_action(Engine::Action::Choose.new(corporation, choice: 'loan'))
        raise game.exception if game.exception
      end

      def max_out_loans
        game.take_loans!(president, game.player_loan_limit - president.loans.size)
        president.spend(president.cash, game.bank)
      end

      def give_away_shares
        bundle = Engine::ShareBundle.new(president.shares_of(corporation).reject(&:president))
        game.share_pool.transfer_shares(bundle, game.share_pool)
      end

      before { float_and_reach_buy_train }

      it 'lets the corporation\'s president raise cash by selling a BIO share at CMV, moving the BIO down' do
        bio = game.bio
        game.share_pool.transfer_shares(Engine::ShareBundle.new(bio.shares_of(bio).first(2)), president,
                                        allow_president_change: false)
        expect(game.value_for_sellable(president, bio)).to eq(90)

        bundle = game.sellable_bundles(president, bio).first
        game.process_action(Engine::Action::SellShares.new(president, shares: bundle.shares,
                                                                      share_price: bundle.price_per_share,
                                                                      percent: bundle.percent))

        expect(game.exception).to be_nil
        expect(president.cash).to eq(90)
        expect(bio.share_price.coordinates).to eq([1, 0])
        expect(bio.par_price).to eq(bio.share_price)
        expect(bio.num_treasury_shares).to eq(9)
      end

      it 'offers the president a loan alongside selling shares' do
        expect(step.actions(corporation)).to eq(%w[sell_shares buy_train choose])
        expect(step.choices).to eq('loan' => 'Take a loan (100 L)')
        expect(step.must_take_player_loan?(corporation)).to be(true)
      end

      it 'takes one loan per choice and lets the corporation buy the train' do
        take_emergency_loan

        expect(president.loans.size).to eq(1)
        expect(president.cash).to eq(100)
        expect(step.actions(corporation)).to eq(%w[sell_shares buy_train])

        train = game.depot.min_depot_train
        game.process_action(Engine::Action::BuyTrain.new(corporation, train: train, price: train.price))
        raise game.exception if game.exception

        expect(corporation.trains.map(&:name)).to eq(['2T'])
        expect(president.cash).to eq(20)
      end

      it 'does not offer a loan to a president at the loan limit' do
        max_out_loans

        expect(step.actions(corporation)).to eq(%w[sell_shares buy_train])
      end

      it 'does not offer a loan once the president can cover the cheapest train' do
        game.bank.spend(game.depot.min_depot_price, president)

        expect(step.actions(corporation)).not_to include('choose')
      end
    end
  end
end

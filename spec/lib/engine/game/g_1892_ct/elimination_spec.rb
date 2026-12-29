# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:players) { %w[a b c] }
  let(:game) { described_class.new(players, seed: 1) }
  let(:bio) { game.bio }
  let(:enr) { game.corporation_by_id('ENR') }
  let(:dhr) { game.corporation_by_id('DHR') }

  def give_shares(corporation, holder, count)
    shares = corporation.shares_of(corporation).reject(&:president).first(count)
    game.share_pool.transfer_shares(Engine::ShareBundle.new(shares), holder, allow_president_change: false)
  end

  def give_short_term_loan(holder, count: 1, total: 120)
    holder.short_term_loans = count
    holder.short_term_return = total
  end

  def eliminate(holder, **kwargs)
    game.eliminate_player!(holder, **kwargs)
  end

  def float_enr_and_dhr
    pass_all
    start_in_stock_round(enr, investor_shares: 2)
    start_in_stock_round(dhr, investor_shares: 2)
  end

  def bankrupt_current_player
    process!(Engine::Action::Bankrupt.new(game.current_entity))
  end

  describe 'nationalization' do
    before { float_enr_and_dhr }

    it 'pays the other holders CMV per share and nothing to the eliminated president' do
      give_shares(enr, player('a'), 2)
      give_shares(enr, player('b'), 3)
      set_cash(player('a'), 0)
      cash = player('b').cash
      bank_cash = game.bank.cash + enr.cash

      eliminate(player('a'))

      expect(player('b').cash).to eq(cash + 201)
      expect(player('a').cash).to eq(0)
      expect(messages).to include('ENR is nationalized at 67 L per share', 'b receives 201 L for 3 shares of ENR')
      expect(messages).not_to include(a_string_starting_with('a receives'))
      expect(messages).not_to include(a_string_including("a's 2 shares of ENR"))
      expect(game.bank.cash).to eq(bank_cash - 201)
    end

    it 'closes the corporation and takes it out of play with its cash and trains' do
      train = game.depot.upcoming.first
      game.buy_train(enr, train, :free)

      eliminate(player('a'))

      expect(enr.closed?).to be(true)
      expect(game.corporations).not_to include(enr)
      expect(enr.cash).to eq(0)
      expect(enr.trains).to be_empty
      expect(train.owner).to be_nil
      expect(train.rusted).to be(true)
      expect(game.depot.upcoming + game.depot.discarded).not_to include(train)
      expect(messages).to include("ENR's trains leave play: #{train.name}", 'ENR closes')
    end

    it 'closes the privates the corporation owns' do
      scmc = game.company_by_id('SCMC')
      give_company(scmc, enr)

      eliminate(player('a'))

      expect(scmc.closed?).to be(true)
      expect(messages).to include("ENR's companies close: SCMC")
    end

    it 'removes the destination icons and keeps the other corporations\' icons' do
      icon_names = lambda do |hex_id|
        game.hex_by_id(hex_id).tile.icons.map(&:name)
      end
      expect(game.destinations(enr).map(&icon_names)).to all(include('ENR_destination'))

      eliminate(player('a'))

      expect(game.destinations(enr).map(&icon_names)).to all(satisfy { |names| !names.include?('ENR_destination') })
      expect(game.destinations(dhr).map(&icon_names)).to all(include('DHR_destination'))
    end

    it 'nationalizes every corporation the eliminated player presides' do
      dhr.owner.shares_of(dhr).find(&:president).then do |share|
        game.share_pool.transfer_shares(share.to_bundle, player('a'), allow_president_change: false)
      end
      dhr.owner = player('a')

      eliminate(player('a'))

      expect([enr, dhr].map(&:closed?)).to eq([true, true])
      expect(game.corporations.map(&:id)).not_to include('ENR', 'DHR')
    end

    it 'leaves the BIO open when the eliminated player presides it' do
      give_shares(bio, player('a'), 2)
      allow(bio).to receive(:owner).and_return(player('a'))

      eliminate(player('a'))

      expect(bio.closed?).to be(false)
      expect(game.corporations).to include(bio)
      expect(game.share_pool.num_shares_of(bio)).to eq(2)
    end

    it 'does not change the certificate limit' do
      limit = game.cert_limit

      eliminate(player('a'))

      expect(game.cert_limit).to eq(limit)
    end

    describe "the corporation's Investor Private" do
      let(:investor) { game.investor_company(enr) }

      it 'pays N x CMV to another player who owns it, then closes' do
        give_company(investor, player('b'))
        cash = player('b').cash

        eliminate(player('a'))

        expect(player('b').cash).to eq(cash + 134)
        expect(investor.closed?).to be(true)
        expect(messages).to include("b receives 134 L for 2 shares of #{investor.name}", "#{investor.name} closes")
      end

      it 'pays N x CMV to a corporation that owns it' do
        give_company(investor, dhr)
        cash = dhr.cash

        eliminate(player('a'))

        expect(dhr.cash).to eq(cash + 134)
        expect(investor.closed?).to be(true)
      end

      it 'pays nothing when the eliminated player owns it, and does not sell it to the Bank' do
        give_company(investor, player('a'))
        set_cash(player('a'), 0)

        eliminate(player('a'))

        expect(investor.closed?).to be(true)
        expect(investor.owner).not_to eq(game.bank)
        expect(messages).not_to include(a_string_including("#{investor.name} goes to"))
        expect(messages).not_to include(a_string_including("for 2 shares of #{investor.name}"))
      end

      it 'pays nothing when the Bank owns it' do
        expect(investor.owner).to eq(game.bank)
        bank_cash = game.bank.cash + enr.cash + player('a').cash

        eliminate(player('a'))

        expect(investor.closed?).to be(true)
        expect(game.bank.cash).to eq(bank_cash)
      end
    end
  end

  describe 'depot train removal' do
    full_stock = {
      '2T' => 5,
      '3T' => 4,
      '2+2' => 3,
      '3+1' => 3,
      '2D+2' => 2,
      '2+2W' => 2,
      '5T' => 2,
      '4E' => 2,
      '3D+3' => 20,
    }.freeze

    removals = {
      'a full depot' => [{}, %w[3T 2+2]],
      'the current rank down to its last train' => [{ '2T' => 1 }, %w[3T 2+2]],
      'the current rank 3T' => [{ '2T' => 0 }, %w[2+2 3+1]],
      'the current rank 2+2' => [{ '2T' => 0, '3T' => 0 }, %w[3+1 2D+2]],
      'the current rank 3+1' => [{ '2T' => 0, '3T' => 0, '2+2' => 0 }, %w[2D+2 2+2W]],
      'the current rank 2D+2' => [{ '2T' => 0, '3T' => 0, '2+2' => 0, '3+1' => 0 }, %w[2+2W 5T]],
      'the current rank 2+2W' => [{ '2T' => 0, '3T' => 0, '2+2' => 0, '3+1' => 0, '2D+2' => 0 }, %w[5T 4E]],
      'the current rank 5T, one rank before the I trains' =>
        [{ '2T' => 0, '3T' => 0, '2+2' => 0, '3+1' => 0, '2D+2' => 0, '2+2W' => 0 }, %w[4E]],
      'the current rank 4E, only I trains after it' =>
        [{ '2T' => 0, '3T' => 0, '2+2' => 0, '3+1' => 0, '2D+2' => 0, '2+2W' => 0, '5T' => 0 }, []],
      'only I trains left' =>
        [{ '2T' => 0, '3T' => 0, '2+2' => 0, '3+1' => 0, '2D+2' => 0, '2+2W' => 0, '5T' => 0, '4E' => 0 }, []],
      'the first rank down to its last train' => [{ '3T' => 1 }, %w[2+2 3+1]],
      'the second rank down to its last train' => [{ '2+2' => 1 }, %w[3T 3+1]],
      'both ranks down to their last train' => [{ '3T' => 1, '2+2' => 1 }, %w[3+1 2D+2]],
      'a sold-out rank skipped' => [{ '2+2' => 0 }, %w[3T 3+1]],
      'every rank but the last down to its last train' =>
        [{ '3T' => 1, '2+2' => 1, '3+1' => 1, '2D+2' => 1, '2+2W' => 1, '5T' => 1 }, %w[4E]],
      'every rank down to its last train' =>
        [{ '3T' => 1, '2+2' => 1, '3+1' => 1, '2D+2' => 1, '2+2W' => 1, '5T' => 1, '4E' => 1 }, []],
    }.freeze

    def depot_counts
      game.depot.upcoming.group_by(&:name).transform_values(&:size)
    end

    def reduce_depot_to(counts)
      counts.each do |name, count|
        trains = game.depot.upcoming.select { |train| train.name == name }
        trains.first(trains.size - count).each { |train| game.depot.remove_train(train) }
      end
    end

    def removed_trains
      messages.grep(/is removed from the depot/).map { |message| message.split[1] }
    end

    def expected_counts(stock, removed)
      counts = stock.reject { |_, count| count.zero? }
      removed.each { |name| counts[name] -= 1 }
      counts
    end

    context 'with the Nationalization removes trains rule' do
      let(:game) { described_class.new(players, seed: 1, optional_rules: %i[nationalization_removes_trains]) }

      removals.each do |depot, (changes, removed)|
        it "removes #{removed.empty? ? 'no train' : removed.join(' and ')} with #{depot}" do
          float_enr_and_dhr
          reduce_depot_to(changes)
          stock = full_stock.merge(changes)

          eliminate(player('a'))

          expect(removed_trains).to eq(removed)
          expect(depot_counts).to eq(expected_counts(stock, removed))
        end
      end

      it 'logs each removal with the trains of that rank left' do
        float_enr_and_dhr

        eliminate(player('a'))

        expect(messages).to include('A 3T train is removed from the depot (3 left)',
                                    'A 2+2 train is removed from the depot (2 left)')
      end

      it 'removes trains once per nationalized corporation, each after its nationalization' do
        float_enr_and_dhr
        dhr.owner = player('a')

        eliminate(player('a'))

        expect(removed_trains).to eq(%w[3T 2+2 3T 2+2])
        expect(depot_counts).to eq(full_stock.merge('3T' => 2, '2+2' => 1))
        enr_at = messages.index('ENR is nationalized at 67 L per share')
        dhr_at = messages.index('DHR is nationalized at 67 L per share')
        expect(messages[enr_at...dhr_at].grep(/is removed from the depot/).size).to eq(2)
        expect(messages[dhr_at..].grep(/is removed from the depot/).size).to eq(2)
      end

      it 'removes no train when the eliminated player presides over no corporation' do
        eliminate(player('a'))

        expect(removed_trains).to be_empty
        expect(depot_counts).to eq(full_stock)
      end

      it 'shifts to later ranks on each removal, down to the last train of each rank' do
        3.times { game.remove_depot_trains! }

        expect(removed_trains).to eq(%w[3T 2+2 3T 2+2 3T 3+1])
        expect(depot_counts).to eq(full_stock.merge('3T' => 1, '2+2' => 1, '3+1' => 2))

        5.times { game.remove_depot_trains! }

        expect(depot_counts).to eq(full_stock.merge('3T' => 1, '2+2' => 1, '3+1' => 1, '2D+2' => 1, '2+2W' => 1,
                                                    '5T' => 1, '4E' => 1))
        expect(removed_trains.size).to eq(11)
      end

      it 'exempts the 2P and the I trains' do
        expect(game.train_removal_exempt?(game.permanent_train)).to be(true)
        expect(game.train_removal_exempt?(game.depot.upcoming.find { |train| train.name == '3D+3' })).to be(true)
        expect(game.train_removal_exempt?(game.depot.upcoming.first)).to be(false)
      end

      it 'leaves the bank pool and the reserved train alone' do
        float_enr_and_dhr
        game.reserve_train!
        reserved = game.instance_variable_get(:@reserved_train)
        pool_train = game.depot.upcoming.find { |train| train.name == '2+2' }
        game.depot.remove_train(pool_train)
        game.depot.reclaim_train(pool_train)

        eliminate(player('a'))

        expect(game.depot.discarded).to include(pool_train)
        expect(game.depot.upcoming).not_to include(reserved)
        expect(depot_counts).to eq(full_stock.merge('3T' => 2, '2+2' => 1))
      end

      it 'does not change the phase' do
        float_enr_and_dhr
        reduce_depot_to('2T' => 0, '3T' => 0)
        phase = game.phase.name

        eliminate(player('a'))

        expect(game.phase.name).to eq(phase)
      end
    end

    context 'without the Nationalization removes trains rule' do
      removals.each_key do |depot|
        it "removes no train with #{depot}" do
          float_enr_and_dhr
          changes = removals[depot].first
          reduce_depot_to(changes)

          eliminate(player('a'))

          expect(removed_trains).to be_empty
          expect(depot_counts).to eq(full_stock.merge(changes).reject { |_, count| count.zero? })
        end
      end

      it 'is off by default' do
        expect(game.nationalization_removes_trains?).to be(false)
      end
    end
  end

  describe 'liquidation' do
    before do
      float_enr_and_dhr
      set_cash(player('a'), 0)
    end

    it 'sends shares of other corporations to the Bank Pool at CMV without moving the price' do
      give_shares(dhr, player('a'), 3)

      eliminate(player('a'))

      expect(game.share_pool.num_shares_of(dhr)).to eq(3)
      expect(dhr.share_price.price).to eq(67)
      expect(dhr.owner).to eq(player('b'))
      expect(messages).to include("a's 3 shares of DHR go to the Bank Pool for 201 L",
                                  "a's remaining 201 L goes to The Bank")
    end

    it 'ignores the Bank Pool limit' do
      give_shares(dhr, player('a'), 6)

      eliminate(player('a'))

      expect(game.share_pool.percent_of(dhr)).to be > game.class::MARKET_SHARE_LIMIT
      expect(dhr.owner).to eq(player('b'))
    end

    it 'sends BIO shares to the Bank Pool at CMV without moving the price' do
      give_shares(bio, player('a'), 2)

      eliminate(player('a'))

      expect(game.share_pool.num_shares_of(bio)).to eq(2)
      expect(bio.share_price.price).to eq(90)
      expect(messages).to include("a's 2 shares of BIO go to the Bank Pool for 180 L")
    end

    it 'sends a kept private to the Bank at face value, where it can be bought again' do
      atco = game.company_by_id('ATCo')
      give_company(atco, player('a'))

      eliminate(player('a'))

      expect(atco.closed?).to be(false)
      expect(atco.owner).to eq(game.bank)
      expect(player('a').companies).to be_empty
      expect(game.buyable_bank_owned_companies).to include(atco)
      expect(messages).to include("#{atco.name} goes to The Bank for #{game.format_currency(atco.value)}")
    end

    it "sends another corporation's Investor Private to the Bank at N x CMV" do
      investor = game.investor_company(dhr)
      give_company(investor, player('a'))

      eliminate(player('a'))

      expect(investor.closed?).to be(false)
      expect(investor.owner).to eq(game.bank)
      expect(investor.num_shares_of(dhr)).to eq(2)
      expect(messages).to include("#{investor.name} goes to The Bank for 134 L")
    end

    it 'closes a private that is not on the keep-list, worth nothing' do
      scmc = game.company_by_id('SCMC')
      give_company(scmc, player('a'))

      eliminate(player('a'))

      expect(scmc.closed?).to be(true)
      expect(messages).to include("#{scmc.name} closes")
      expect(messages).not_to include(a_string_starting_with("a's remaining"))
    end

    it 'closes a player-held 3TR and leaves its reserved train out of the depot' do
      reserve = game.company_by_id('3TR')
      give_company(reserve, player('a'))
      game.reserve_train!
      train = game.reserved_train

      eliminate(player('a'))

      expect(reserve.closed?).to be(true)
      expect(game.depot.upcoming).not_to include(train)
    end

    it 'keeps every listed private and closes all the others' do
      kept = %w[ATCo CTCo BTLC DT&E PhSN 2PT SD&O Mt&B DALi ANCo]
      privates = game.companies.reject { |company| game.investor?(company) || company.owner&.corporation? }
      privates.each { |company| give_company(company, player('a')) }

      eliminate(player('a'))

      expect(privates.reject(&:closed?).map(&:id)).to match_array(kept)
      expect(privates.select(&:closed?).map(&:id)).to match_array(privates.map(&:id) - kept)
      expect(kept).not_to include('DLEg')
    end
  end

  describe 'debt settlement' do
    before { pass_all }

    let(:eliminated) { player('a') }

    def loans(count)
      game.take_loans!(eliminated, count)
    end

    it 'pays everything in order and sends the surplus to the Bank' do
      loans(3)
      give_short_term_loan(eliminated)
      set_cash(eliminated, 500)
      bank_cash = game.bank.cash

      eliminate(eliminated)

      expect(messages_since('-- a is bankrupt')).to eq([
        '-- a is bankrupt and is eliminated from the game --',
        'a pays 30 L of 30 L Open-Term interest to the BIO',
        'a pays 20 L of 20 L Short-Term interest to the BIO',
        'a repays 3 of 3 Open-Term Loans for 300 L; 0 are lost',
        'a pays 100 L of 100 L Short-Term principal to The Bank',
        "a's remaining 50 L goes to The Bank",
      ])
      expect(bio.cash).to eq(50)
      expect(game.bank.cash).to eq(bank_cash + 450)
      expect(game.loan_pool.size).to eq(game.bio_loan_count)
      expect([eliminated.cash, eliminated.loans, eliminated.short_term_return]).to eq([0, [], 0])
    end

    it 'repays whole loans only and loses the rest' do
      loans(3)
      give_short_term_loan(eliminated)
      set_cash(eliminated, 300)

      eliminate(eliminated)

      expect(messages).to include('a repays 2 of 3 Open-Term Loans for 200 L; 1 is lost',
                                  'a pays 50 L of 100 L Short-Term principal to The Bank')
      expect(game.loan_pool.size).to eq(game.bio_loan_count - 1)
      expect(messages).not_to include(a_string_including('angry'))
    end

    it 'removes one loan from the pool when only the Short-Term interest is short' do
      loans(3)
      give_short_term_loan(eliminated)
      set_cash(eliminated, 40)

      eliminate(eliminated)

      expect(messages).to include('a pays 30 L of 30 L Open-Term interest to the BIO',
                                  'a pays 10 L of 20 L Short-Term interest to the BIO',
                                  'a repays 0 of 3 Open-Term Loans for 0 L; 3 are lost',
                                  'a pays 0 L of 100 L Short-Term principal to The Bank',
                                  'The angry BIO removes 1 loan from the pool')
      expect(game.loan_pool.size).to eq(game.bio_loan_count - 4)
    end

    it 'removes one loan from the pool when the Open-Term interest is short and there is no Short-Term Loan' do
      loans(3)
      set_cash(eliminated, 10)

      eliminate(eliminated)

      expect(messages).to include('a pays 10 L of 30 L Open-Term interest to the BIO',
                                  'The angry BIO removes 1 loan from the pool')
      expect(messages_since('-- a is bankrupt')).not_to include(a_string_including('Short-Term'))
      expect(game.loan_pool.size).to eq(game.bio_loan_count - 4)
    end

    it 'removes one loan from the pool when only a Short-Term Loan is held and its interest is short' do
      give_short_term_loan(eliminated)
      set_cash(eliminated, 15)

      eliminate(eliminated)

      expect(messages).to include('a pays 15 L of 20 L Short-Term interest to the BIO',
                                  'The angry BIO removes 1 loan from the pool')
      expect(messages_since('-- a is bankrupt')).not_to include(a_string_including('Open-Term'))
      expect(game.loan_pool.size).to eq(game.bio_loan_count - 1)
    end

    it 'removes two loans from the pool when both interests are short' do
      loans(3)
      give_short_term_loan(eliminated)
      set_cash(eliminated, 25)

      eliminate(eliminated)

      expect(messages).to include('a pays 25 L of 30 L Open-Term interest to the BIO',
                                  'a pays 0 L of 20 L Short-Term interest to the BIO',
                                  'The angry BIO removes 2 loans from the pool')
      expect(bio.cash).to eq(25)
      expect(game.loan_pool.size).to eq(game.bio_loan_count - 5)
    end

    it 'takes what is left in the pool when it holds fewer loans than the penalty' do
      loans(3)
      give_short_term_loan(eliminated)
      set_cash(eliminated, 0)
      game.loan_pool.pop(game.loan_pool.size - 1)

      eliminate(eliminated)

      expect(messages).to include('The angry BIO removes 1 loan from the pool')
      expect(game.loan_pool).to be_empty
    end

    it 'settles nothing for a player without loans and sends the cash to the Bank' do
      set_cash(eliminated, 70)

      eliminate(eliminated)

      expect(messages_since('-- a is bankrupt')).to eq([
        '-- a is bankrupt and is eliminated from the game --',
        "a's remaining 70 L goes to The Bank",
      ])
      expect(game.loan_pool.size).to eq(game.bio_loan_count)
    end

    it 'pays the debts from the liquidated assets' do
      loans(3)
      set_cash(eliminated, 0)
      atco = game.company_by_id('ATCo')
      give_company(atco, eliminated)

      eliminate(eliminated)

      expect(messages).to include("#{atco.name} goes to The Bank for #{game.format_currency(atco.value)}",
                                  'a pays 30 L of 30 L Open-Term interest to the BIO')
      expect(messages).not_to include(a_string_including('angry'))
    end

    it 'charges the Open-Term interest it is given instead of the current one' do
      loans(3)
      set_cash(eliminated, 0)

      eliminate(eliminated, open_term_interest: 0)

      expect(messages).not_to include(a_string_including('Open-Term interest'))
      expect(messages).not_to include(a_string_including('angry'))
    end

    it 'logs the Prime rate rising when the angry BIO removes loans' do
      loans(3)
      game.take_loans!(player('b'), 1)
      set_cash(eliminated, 0)
      expect(game.prime_rate).to eq(5)

      eliminate(eliminated)

      expect(game.prime_rate).to eq(10)
      expect(messages.last).to eq('Prime rate rises from 5% to 10%')
    end

    it 'logs the Prime rate falling when repaid loans return to the pool' do
      loans(3)
      game.take_loans!(player('b'), 2)
      set_cash(eliminated, 1000)
      expect(game.prime_rate).to eq(10)

      eliminate(eliminated)

      expect(game.prime_rate).to eq(5)
      expect(messages.last).to eq('Prime rate falls from 10% to 5%')
    end
  end

  describe 'during the Operating Round' do
    let(:corporation) { enr }
    let(:president) { player('a') }

    def reach_emergency_train_purchase
      pass_all
      game.players.each { |p| game.bank.spend(500, p) }
      start_in_stock_round(enr)
      start_in_stock_round(dhr)
      pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::BuyTrain)
      allow(game).to receive(:must_buy_train?).and_return(true)
      raise 'ENR expected to operate first' unless game.current_entity == enr

      enr.spend(enr.cash, game.bank)
      game.take_loans!(president, game.player_loan_limit)
      president.spend(president.cash, game.bank)
    end

    def play_until_finished
      until game.finished
        entity = game.current_entity
        train = game.depot.upcoming.first
        if game.round.active_step.is_a?(Engine::Game::G1892CT::Step::BuyTrain) && entity.trains.empty?
          process!(Engine::Action::BuyTrain.new(entity, train: train, price: train.price))
        else
          pass_turn
        end
      end
    end

    before { reach_emergency_train_purchase }

    it 'eliminates the president, charges the Open-Term interest, and the game goes on' do
      interest = game.player_interest_owed(president)
      game.process_action(Engine::Action::Bankrupt.new(enr))
      raise game.exception if game.exception

      expect(president.bankrupt).to be(true)
      expect(game.finished).to be(false)
      expect(enr.closed?).to be(true)
      expect(messages).to include("a pays 0 L of #{game.format_currency(interest)} Open-Term interest to the BIO",
                                  'The angry BIO removes 1 loan from the pool')
      expect(game.current_entity).to eq(dhr)
    end

    it 'leaves the home token on the map as a blocker' do
      home = game.hex_by_id(enr.coordinates)
      game.process_action(Engine::Action::Bankrupt.new(enr))
      raise game.exception if game.exception

      expect(home.tile.cities.flat_map(&:tokens).compact.map(&:corporation)).to include(enr)
    end

    it 'rejects bankruptcy for a corporation whose president can still raise cash' do
      president.loans.pop
      game.process_action(Engine::Action::Bankrupt.new(enr))

      expect(game.exception).to be_a(Engine::GameError)
      expect(president.bankrupt).to be_falsy
    end

    it 'leaves the depot alone without the Nationalization removes trains rule' do
      depot = game.depot.upcoming.size
      game.process_action(Engine::Action::Bankrupt.new(enr))
      raise game.exception if game.exception

      expect(game.depot.upcoming.size).to eq(depot)
    end

    it 'plays out the OR set and the Bank Round after the second-to-last elimination' do
      eliminate(player('c'))
      game.process_action(Engine::Action::Bankrupt.new(enr))
      raise game.exception if game.exception

      expect(game.finished).to be(false)
      expect(game.current_entity).to eq(dhr)
      expect(game.game_ending_description).to eq('Elimination : Game ends after the BIO dividend of BR 1')

      allow(game).to receive(:must_buy_train?).and_call_original
      play_until_finished

      operating = messages_since('-- Operating Round 1.2')
      expect(operating.first).to eq('-- Operating Round 1.2 (of 2) --')
      expect(operating).to include('-- Bank Round 1 --', 'BIO collected 0 L interest and pays a dividend of 0 L (0 L per share)')
      expect(operating.last).to start_with('-- Game over')
      expect(game.game_end_reason).to eq(:last_player_standing)
      expect(game.round).to be_a(Engine::Game::G1892CT::Round::Bank)
      expect(game.result.keys).to eq([player('b'), player('a'), player('c')].map(&:id))
      expect(game.result.values.drop(1)).to eq([-200_000, -300_000])
    end

    context 'with the last running Corp' do
      def reach_emergency_train_purchase
        pass_all
        game.players.each { |p| game.bank.spend(500, p) }
        start_in_stock_round(enr)
        pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::BuyTrain)
        allow(game).to receive(:must_buy_train?).and_return(true)

        enr.spend(enr.cash, game.bank)
        game.take_loans!(president, game.player_loan_limit)
        president.spend(president.cash, game.bank)
      end

      it 'ends the Operating Round when it closes during its run and skips the next one' do
        game.process_action(Engine::Action::Bankrupt.new(enr))
        raise game.exception if game.exception

        expect(enr.closed?).to be(true)
        expect(game.finished).to be(false)
        expect(game.round).to be_a(Engine::Game::G1892CT::Round::Loan)
        expect(messages_since('-- Operating Round 1.2'))
          .to include('No public corporations => Operating Round 1.2 (of 2) is skipped', '-- Bank Round 1 --')
        expect(game.remaining_players.map(&:name)).to eq(%w[b c])
      end

      it 'ends the game after the BIO dividend when no player is left' do
        eliminate(player('b'))
        eliminate(player('c'))
        game.process_action(Engine::Action::Bankrupt.new(enr))
        raise game.exception if game.exception

        after = messages_since('-- Operating Round 1.2')
        expect(after).to include('No public corporations => Operating Round 1.2 (of 2) is skipped')
        expect(after.index { |message| message.start_with?('BIO collected') }).to be < after.size - 1
        expect(after.last).to start_with('-- Game over')
        expect(game.finished).to be(true)
        expect(game.game_end_reason).to eq(:all_players_eliminated)
        expect(game.game_ending_description).to eq('All players eliminated')
        expect(game.remaining_players).to be_empty
        expect(game.result).to eq(player('a').id => -100_000, player('c').id => -200_000, player('b').id => -300_000)
      end
    end

    context 'with the Nationalization removes trains rule' do
      let(:game) { described_class.new(players, seed: 1, optional_rules: %i[nationalization_removes_trains]) }

      it 'removes the depot trains on bankruptcy, and the next corporation can still buy a train' do
        depot = game.depot.upcoming.size
        game.process_action(Engine::Action::Bankrupt.new(enr))
        raise game.exception if game.exception

        expect(game.depot.upcoming.size).to eq(depot - 2)
        expect(messages).to include('A 3T train is removed from the depot (3 left)',
                                    'A 2+2 train is removed from the depot (2 left)')
        expect(game.current_entity).to eq(dhr)

        pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::BuyTrain)
        game.process_action(Engine::Action::BuyTrain.new(dhr, train: game.depot.upcoming.first, price: 80))
        raise game.exception if game.exception

        expect(dhr.trains.map(&:name)).to eq(%w[2T])
      end
    end
  end

  describe 'during the Bank Round' do
    it 'goes on collecting from the next debtor and pays the dividend' do
      take_loans_in_first_loan_round('b' => 3, 'c' => 1)
      set_cash(player('b'), 5)
      allow(game).to receive(:can_take_emergency_loan?).and_return(false)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      expect(game.current_entity).to eq(player('b'))
      bankrupt_current_player

      expect(player('b').bankrupt).to be(true)
      expect(messages_since('-- Bank Round')).to include('b pays 5 L of 30 L Open-Term interest to the BIO',
                                                         'Prime rate rises from 5% to 10%',
                                                         'c owes 10 L interest (1 loan at 10%+0%)',
                                                         'c pays 10 L interest to the BIO',
                                                         'BIO collected 15 L interest and pays a dividend of 0 L '\
                                                         '(0 L per share)')
      expect(game.finished).to be(false)
    end

    it 'collects the Short-Term interest of a player eliminated on Open-Term interest, then skips the return' do
      pass_all
      place_company('ATCo')
      pass_until_round(Engine::Game::G1892CT::Round::Loan)
      acts = ['1', { 'slot' => 0, 'price' => 120 }]
      until game.round.is_a?(Engine::Game::G1892CT::Round::Stock)
        game.current_entity == player('c') && !acts.empty? ? choose(acts.shift) : pass_turn
      end
      set_cash(player('c'), 0)
      allow(game).to receive(:can_take_emergency_loan?).and_return(false)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)
      expect(game.current_entity).to eq(player('c'))
      %w[CTCo DT&E].each { |sym| give_company(game.company_by_id(sym), player('c')) }

      bankrupt_current_player

      expect(messages_since('-- Bank Round')).to include('c pays 5 L of 5 L Open-Term interest to the BIO',
                                                         'c pays 20 L of 20 L Short-Term interest to the BIO',
                                                         'c repays 0 of 1 Open-Term Loan for 0 L; 1 is lost',
                                                         'c pays 75 L of 100 L Short-Term principal to The Bank',
                                                         'BIO collected 25 L interest and pays a dividend of 10 L '\
                                                         '(1 L per share)')
      expect(messages_since('-- Bank Round')).not_to include(a_string_including('owes 120 L'))
      expect(messages_since('-- Bank Round')).not_to include(a_string_including('angry'))
    end

    it 'pays the elimination interest out in the next BIO dividend' do
      pass_all
      game.take_loans!(player('a'), 3)
      set_cash(player('a'), 30)
      give_shares(bio, player('b'), 1)

      eliminate(player('a'))
      expect(bio.cash).to eq(30)
      game.pay_bio_dividend!

      expect(messages).to include('BIO collected 30 L interest and pays a dividend of 10 L (1 L per share)')
    end
  end

  describe 'after an elimination' do
    it 'skips the eliminated player in the Loan, Stock and Bank Rounds' do
      take_loans_in_first_loan_round('b' => 3, 'c' => 1)
      set_cash(player('b'), 0)
      eliminate(player('b'))
      seen = Hash.new { |hash, key| hash[key] = [] }

      until game.turn == 3 || game.finished
        seen[game.round.class.name.split('::').last] << game.current_entity
        pass_turn
      end

      %w[Stock Bank Loan].each do |round|
        expect(seen[round]).not_to be_empty
        expect(seen[round]).not_to include(player('b'))
      end
    end

    it 'skips the eliminated player in the Auction Round' do
      pass_all
      eliminate(player('b'))
      place_company('ATCo')
      pass_until_round(Engine::Game::G1892CT::Round::Auction)
      seen = []

      while game.round.is_a?(Engine::Game::G1892CT::Round::Auction)
        seen << game.current_entity
        pass_turn
      end

      expect(seen).not_to be_empty
      expect(seen).not_to include(player('b'))
    end

    it 'ends the game after the next BIO dividend when only one player is left' do
      pass_all
      eliminate(player('b'))
      expect(game.game_ending_description).to be_nil
      set_cash(player('c'), 0)
      game.take_loans!(player('c'), 1)
      allow(game).to receive(:can_take_emergency_loan?).and_return(false)

      eliminate(player('c'))
      pass_turn

      dividend = messages.index { |message| message.start_with?('BIO collected') }
      expect(game.finished).to be(true)
      expect(game.game_end_reason).to eq(:last_player_standing)
      expect(game.round).to be_a(Engine::Game::G1892CT::Round::Bank)
      expect(messages.index { |message| message.start_with?('-- Game over') }).to be > dividend
      expect(game.result.keys).to eq([player('a').id, player('c').id, player('b').id])
    end

    it 'scores each eliminated player by the number of players left after the elimination' do
      pass_all
      eliminate(player('b'))
      eliminate(player('c'))

      expect(game.elimination_scores).to eq(player('b') => -300_000, player('c') => -200_000)
    end

    context 'with four players' do
      let(:players) { %w[a b c d] }

      it 'ranks the survivors by value, then the eliminated players, last eliminated first' do
        pass_all
        eliminate(player('c'))
        eliminate(player('d'))
        game.bank.spend(100, player('b'))

        expect(game.result.keys).to eq([player('b'), player('a'), player('d'), player('c')].map(&:id))
        expect(game.result.values.last(2)).to eq([-300_000, -400_000])
      end

      it 'scores survivors as their value minus their Open-Term Loans' do
        pass_all
        game.take_loans!(player('a'), 2)
        value = game.player_value(player('a'))

        expect(value).to eq(player('a').cash - 200)
        expect(game.result[player('a').id]).to eq(value)
      end
    end
  end

  describe 'the final Bank Round' do
    def reach_final_loan_round
      pass_all
      place_company('ATCo')
      pass_until_round(Engine::Game::G1892CT::Round::Loan)
      pass_turn until game.turn == 2
      game.phase.next! until game.phase.name == 'I'
      pass_turn until game.turn == 3
    end

    it 'ends after the BIO dividend without a repayment sub-round' do
      reach_final_loan_round
      game.take_loans!(player('a'), 2)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      expect(game.finished).to be(true)
      expect(game.game_end_reason).to eq(:final_phase)
      dividend = messages.rindex { |message| message.start_with?('BIO collected') }
      expect(messages[dividend..]).not_to include(a_string_including('repays'))
      expect(player('a').loans.size).to eq(2)
    end

    it 'ends after the BIO dividend when a player is eliminated in it' do
      reach_final_loan_round
      game.take_loans!(player('b'), 3)
      set_cash(player('b'), 0)
      allow(game).to receive(:can_take_emergency_loan?).and_return(false)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)
      expect(game.finished).to be(false)
      expect(game.current_entity).to eq(player('b'))

      bankrupt_current_player

      expect(game.finished).to be(true)
      expect(game.game_end_reason).to eq(:final_phase)
      expect(messages).to include(a_string_starting_with('BIO collected'))
      expect(game.result.keys.last).to eq(player('b').id)
    end

    it 'describes the end as after the BIO dividend of the final Bank Round' do
      reach_final_loan_round

      expect(game.game_ending_description).to eq('First I train was purchased : Game ends after the BIO dividend of BR 3')
    end
  end
end

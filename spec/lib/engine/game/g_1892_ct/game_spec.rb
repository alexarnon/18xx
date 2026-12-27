# frozen_string_literal: true

require 'spec_helper'
require 'engine/auto_router'

describe Engine::Game::G1892CT::Game do
  let(:game) { described_class.new(%w[a b c], seed: 1) }

  def available_syms
    game.buyable_bank_owned_companies.map(&:sym)
  end

  def advance_to_phase(name)
    game.phase.next! until game.phase.name == name
  end

  def pass_all
    game.players.size.times { game.process_action(Engine::Action::Pass.new(game.current_entity)) }
  end

  def round_name
    game.round.class.name.split('::').last
  end

  def pass_turn
    game.process_action(Engine::Action::Pass.new(game.current_entity))
  end

  def pass_until_round(klass)
    until game.round.is_a?(klass)
      pass_turn
      raise game.exception if game.exception
    end
  end

  def pass_bidding
    pass_turn while game.round.active_step.is_a?(Engine::Game::G1892CT::Step::AuctionBid)
  end

  def place_company(sym, price: nil)
    company = game.company_by_id(sym)
    game.process_action(Engine::Action::Bid.new(game.current_entity, company: company, price: price || company.value))
    company
  end

  def start_in_stock_round(corporation, par: 67, investor_shares: 0)
    share_price = game.stock_market.par_prices.find { |price| price.price == par }
    price = game.round_up_to_bid_multiple(par * 2)
    game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: price))
    game.close_auctions!
    game.start_corporation!(game.pending_presidents_shares.first, share_price)
    game.start_investor!(corporation, investor_shares)
  end

  describe 'investor privates' do
    it 'creates one investor private per railway corporation' do
      investors = game.companies.select { |company| game.investor?(company) }
      railways = game.corporations.reject { |corporation| corporation == game.bio }

      expect(investors.size).to eq(railways.size)
      expect(investors.map { |company| game.investor_corporation(company) }).to match_array(railways)
      expect(game.company_by_id('INV-ENR').name).to eq('Investor: Egyptian National Railways')
    end

    it 'starts without an owner and is not available' do
      investors = game.companies.select { |company| game.investor?(company) }

      expect(investors.map(&:owner).uniq).to eq([nil])
      expect(available_syms).not_to include(*investors.map(&:sym))
    end

    it 'shows the shares an investor holds on its card and on its corporation' do
      enr = game.corporation_by_id('ENR')
      investor = game.investor_company(enr)
      expect(game.company_status_str(investor)).to be_nil
      expect(game.status_array(enr).map(&:first)).not_to include(a_string_starting_with('Investor'))

      pass_all
      start_in_stock_round(enr, investor_shares: 2)

      expect(game.company_status_str(investor)).to eq('Holds 2 shares (20%) of ENR')
      expect(game.status_array(enr).first).to eq(['Investor holds 2 shares (20%)'])
    end

    it 'shows nothing for a corporation started without investor shares' do
      enr = game.corporation_by_id('ENR')
      pass_all
      start_in_stock_round(enr, investor_shares: 0)

      expect(game.company_status_str(game.investor_company(enr))).to be_nil
      expect(game.status_array(enr).map(&:first)).not_to include(a_string_starting_with('Investor'))
    end
  end

  describe 'regular privates' do
    it 'start in the bank pool' do
      regular = game.companies.reject { |company| game.investor?(company) }

      expect(regular.map(&:owner).uniq).to eq([game.bank])
    end

    it 'offers only yellow privates in the first stock round' do
      pass_all

      expect(game.round).to be_a(Engine::Round::Stock)
      step = game.round.active_step
      placeable = game.companies.select { |company| step.can_bid_company?(game.current_entity, company) }
      expect(placeable.map(&:sym)).to match_array(%w[ATCo CTCo PhSN 2PT])
    end

    it 'makes privates available by phase colour' do
      expect(available_syms).to match_array(%w[ATCo CTCo PhSN 2PT])

      advance_to_phase('B')
      expect(available_syms).to match_array(%w[ATCo CTCo PhSN 2PT BTLC SCMC DT&E CdCS SD&O Mt&B DALi 3TR])

      advance_to_phase('D')
      expect(available_syms).to include('DLEg', 'SSSC')
      expect(available_syms).not_to include('ANCo')

      advance_to_phase('G')
      expect(available_syms).to include('ANCo')
    end
  end

  describe 'private sets' do
    let(:core) { %w[CTCo BTLC SCMC DT&E CdCS DLEg SSSC] }
    let(:optional_1) { %w[ATCo 2PT SD&O Mt&B 3TR] }
    let(:optional_2) { %w[PhSN DALi ANCo] }

    def regular_syms(game)
      game.companies.reject { |company| game.investor?(company) }.map(&:sym)
    end

    def game_with(rule, seed: 1)
      described_class.new(%w[a b c], seed: seed, optional_rules: [rule].compact)
    end

    it 'plays with all privates by default' do
      expect(regular_syms(game)).to match_array(core + optional_1 + optional_2)
    end

    it 'plays with only the Core privates' do
      expect(regular_syms(game_with(:core_only))).to match_array(core)
    end

    it 'adds Optional 1 to the Core' do
      expect(regular_syms(game_with(:core_optional_1))).to match_array(core + optional_1)
    end

    it 'adds Optional 2 to the Core' do
      expect(regular_syms(game_with(:core_optional_2))).to match_array(core + optional_2)
    end

    it 'draws 3 Optional 1 and 2 Optional 2 privates at random' do
      [1, 2, 3, 4].each do |seed|
        syms = regular_syms(game_with(:core_random, seed: seed))

        expect(syms & core).to match_array(core)
        expect((syms & optional_1).size).to eq(3)
        expect((syms & optional_2).size).to eq(2)
      end
    end

    it 'draws the same privates for the same seed' do
      expect(regular_syms(game_with(:core_random, seed: 7))).to eq(regular_syms(game_with(:core_random, seed: 7)))
    end

    it 'closes and logs the privates not in play' do
      g = game_with(:core_optional_2)

      expect(optional_1.map { |sym| g.company_by_id(sym) }).to all(be_closed)
      expect(g.log.map(&:message)).to include("Privates not in play: #{optional_1.join(', ')}")
    end

    it 'keeps the 3T in the depot and gives no 2P train without 3TR and 2PT' do
      g = game_with(:core_only)
      g.phase.next! until g.phase.name == 'D'

      expect(g.depot.upcoming.map(&:name)).to include('3T')
      expect(g.depot.upcoming.map(&:name)).not_to include('2P')
    end
  end

  describe 'upcoming display' do
    it 'lists upcoming corporations and privates by phase colour' do
      expect(game.timeline).to eq([
        'Green (phase B): Corporations: ER, TSL. Privates: BTLC, SCMC, DT&E, CdCS, SD&O, Mt&B, DALi, 3TR',
        'Brown (phase D): Corporations: HJZ, JVR. Privates: DLEg, SSSC',
        'Gray (phase G): Corporations: PR. Privates: ANCo',
      ])
    end

    it 'drops a colour from the timeline once it is available' do
      game.phase.next!
      expect(game.timeline.map { |line| line.split(':').first }).to eq(['Brown (phase D)', 'Gray (phase G)'])
    end

    it 'lists only the privates in play' do
      core_only = described_class.new(%w[a b c], seed: 1, optional_rules: [:core_only])
      expect(core_only.timeline.last).to eq('Gray (phase G): Corporations: PR')
    end

    it 'shows upcoming privates among the bank-held companies' do
      expect(game.unowned_purchasable_companies(nil).map(&:sym)).to include('BTLC', 'ANCo')
    end

    it 'labels privates not yet available with their colour' do
      expect(game.company_status_str(game.company_by_id('BTLC'))).to eq('Available in Green (phase B)')
      expect(game.company_status_str(game.company_by_id('ATCo'))).to be_nil
      game.phase.next!
      expect(game.company_status_str(game.company_by_id('BTLC'))).to be_nil
    end

    it 'labels corporations not yet available with their colour' do
      expect(game.status_str(game.corporation_by_id('ER'))).to eq('Available in Green (phase B)')
      expect(game.status_str(game.corporation_by_id('PR'))).to eq('Available in Gray (phase G)')
      expect(game.status_str(game.corporation_by_id('ENR'))).to be_nil
      expect(game.status_str(game.bio)).to be_nil
      game.phase.next!
      expect(game.status_str(game.corporation_by_id('ER'))).to be_nil
    end

    it 'lists only available corporations in the stock round' do
      game.players.size.times { game.process_action(Engine::Action::Pass.new(game.current_entity)) }
      step = game.round.active_step

      expect(step.visible_corporations.map(&:id)).to eq(%w[ENR DHR JJR])
      game.phase.next!
      expect(step.visible_corporations.map(&:id)).to eq(%w[ENR DHR JJR ER TSL])
    end
  end

  describe 'loan round' do
    def step
      game.round.active_step
    end

    def take_loans(count)
      game.process_action(Engine::Action::Choose.new(game.current_entity, choice: count.to_s))
    end

    let(:players) { game.players.dup }

    it 'starts with 50 loans of 100 L in the BIO at a 5% prime rate' do
      expect(game.loan_pool.size).to eq(50)
      expect(game.loan_value).to eq(100)
      expect(game.prime_rate).to eq(5)
    end

    it 'offers up to 5 loans, paid by the bank' do
      expect(step.choices.keys).to eq(%w[1 2 3 4 5])

      take_loans(3)

      expect(players[0].loans.size).to eq(3)
      expect(players[0].cash).to eq(500)
      expect(game.loan_pool.size).to eq(47)
      expect(game.log.map(&:message).last(2)).to eq(['a takes 3 loans from the BIO and receives 300 L',
                                                     "a's margin rises from 0% to 5%"])
      expect(game.current_entity).to eq(players[1])
    end

    it 'still offers Short-Term Loan bids to a player at the Open-Term Loan limit' do
      take_loans(5)
      game.process_action(Engine::Action::Pass.new(players[1]))
      game.process_action(Engine::Action::Pass.new(players[2]))

      expect(game.current_entity).to eq(players[0])
      expect(step.actions(players[0])).to eq(%w[choose pass])
      expect(step.choices).to eq({})
    end

    it 'logs a prime rate change caused by a loan' do
      take_loans(4)
      expect(game.prime_rate).to eq(5)

      take_loans(1)

      expect(game.prime_rate).to eq(10)
      expect(game.log.map(&:message).last(2)).to eq(['b takes 1 loan from the BIO and receives 100 L',
                                                     'Prime rate rises from 5% to 10%'])
    end

    it 'limits the choices to the loans remaining in the table' do
      game.loan_pool.pop(47)

      expect(step.choices.keys).to eq(%w[1 2 3])
    end

    it 'only offers Short-Term Loan bids when no Open-Term Loans remain' do
      game.loan_pool.clear

      expect(step.actions(game.current_entity)).to eq(%w[choose pass])
      expect(step.choices).to eq({})
    end

    it 'rejects more loans than offered' do
      take_loans(6)

      expect(game.exception).to be_a(Engine::GameError)
    end

    describe 'short-term loans' do
      def bid_short_term_loan(slot, price)
        game.process_action(Engine::Action::Choose.new(game.current_entity, choice: { 'slot' => slot, 'price' => price }))
      end

      def pass_all
        game.players.size.times { game.process_action(Engine::Action::Pass.new(game.current_entity)) }
      end

      def messages
        game.log.map(&:message)
      end

      it 'offers two Short-Term Loan slots in the first Loan Round' do
        expect(game.short_term_loan_slot_count).to eq(2)
        expect(game.short_term_loan_slots.size).to eq(2)
        expect(game.short_term_loan_slots.map(&:bidder)).to all(be_nil)
        expect(messages[messages.index('-- Loan Round 1.1 --') + 1]).to eq('2 Short-Term Loans offered in this Loan Round')
      end

      it 'keeps two Short-Term Loans on offer when none is taken' do
        pass_all

        expect(game.short_term_loan_slot_count).to eq(2)
        expect(messages.last(2)).to eq(['0 Short-Term Loans taken: Short-Term Loans offered 2 - 0 = 2',
                                        '-- Stock Round 1.1 --'])
      end

      it 'takes a taken Short-Term Loan off the offer for the rest of the Game Round' do
        bid_short_term_loan(0, 105)
        pass_all

        expect(game.short_term_loan_slot_count).to eq(1)
        expect(messages).to include('1 Short-Term Loan taken: Short-Term Loans offered 2 - 1 = 1')
        expect(messages.grep(/rise by 1/)).to be_empty
      end

      it 'offers one Short-Term Loan in the next Loan Round of the Game Round after one is taken' do
        bid_short_term_loan(0, 105)
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)

        expect(game.turn).to eq(1)
        expect(game.short_term_loan_slots.size).to eq(1)
        expect(messages[messages.index('-- Loan Round 1.2 --') + 1]).to eq('1 Short-Term Loan offered in this Loan Round')
      end

      it 'offers no more than two Short-Term Loans in total across the Loan Rounds of a Game Round' do
        bid_short_term_loan(0, 105)
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)
        bid_short_term_loan(0, 105)
        pass_all
        place_company('CTCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)

        expect(game.turn).to eq(1)
        expect(game.short_term_loan_slot_count).to eq(0)
        expect(game.short_term_loan_slots).to be_empty
        expect(messages[messages.index('-- Loan Round 1.3 --') + 1]).to eq('0 Short-Term Loans offered in this Loan Round')
        expect(game.round.active_step.choices).not_to be_empty
      end

      it 'offers no Short-Term Loan in a later Loan Round of the Game Round after both are taken' do
        bid_short_term_loan(0, 105)
        bid_short_term_loan(1, 105)
        pass_all

        expect(game.short_term_loan_slot_count).to eq(0)
        expect(messages).to include('2 Short-Term Loans taken: Short-Term Loans offered 2 - 2 = 0')

        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)
        pass_all

        expect(game.round).to be_a(Engine::Game::G1892CT::Round::Stock)
        expect(game.short_term_loan_slot_count).to eq(0)
        expect(messages).to include('0 Short-Term Loans taken: Short-Term Loans offered 0 - 0 = 0')
      end

      it 'raises the offer by 1 at the end of the Bank Round, for the next Game Round' do
        bid_short_term_loan(0, 105)
        bid_short_term_loan(1, 105)
        pass_all

        expect(game.short_term_loan_slot_count).to eq(0)

        pass_until_round(Engine::Game::G1892CT::Round::Loan)

        expect(game.turn).to eq(2)
        expect(game.short_term_loan_slot_count).to eq(1)
        expect(messages).to include('Short-Term Loans offered rise by 1 to 1 (max 2) for the next Game Round')
        expect(messages[messages.index('-- Loan Round 2.1 --') + 1]).to eq('1 Short-Term Loan offered in this Loan Round')
      end

      it 'does not raise the offer above the max at the end of the Bank Round' do
        pass_all
        pass_until_round(Engine::Game::G1892CT::Round::Loan)

        expect(game.turn).to eq(2)
        expect(game.short_term_loan_slot_count).to eq(2)
        expect(messages.grep(/rise by 1/)).to be_empty
      end

      it 'raises the offer at the end of the Bank Round even when WWI skips the next Loan Round' do
        bid_short_term_loan(0, 105)
        pass_all
        advance_to_phase('F')
        pass_turn until game.turn == 2 && game.round.is_a?(Engine::Round::Stock)

        expect(messages).to include('Short-Term Loans offered rise by 1 to 2 (max 2) for the next Game Round',
                                    'WWI: no Loan Round during the Black phase')
        expect(game.short_term_loan_slot_count).to eq(2)
      end

      it 'raises the offer by only 1 per Game Round below the max' do
        stub_const('Engine::Game::G1892CT::Game::SHORT_TERM_LOAN_MAX_SLOTS', 3)
        pass_all

        expect(game.short_term_loan_slot_count).to eq(2)

        pass_until_round(Engine::Game::G1892CT::Round::Loan)

        expect(game.short_term_loan_slot_count).to eq(3)
        expect(messages).to include('Short-Term Loans offered rise by 1 to 3 (max 3) for the next Game Round')
      end

      it 'sets the first bid by phase to 100 L plus 5/10/10/20/10 L' do
        first_bids = {}
        loop do
          first_bids[game.phase.tiles.last] ||= game.min_short_term_loan_bid(game.short_term_loan_slots[0])
          break unless game.phase.upcoming

          game.phase.next!
        end

        expect(first_bids).to eq(yellow: 105, green: 110, brown: 110, black: 120, gray: 110)
      end

      it 'starts the bidding at 105 L and raises it in 5 L steps' do
        bid_short_term_loan(0, 105)
        bid_short_term_loan(0, 115)

        expect(game.short_term_loan_slots[0].bidder).to eq(players[1])
        expect(game.short_term_loan_slots[0].price).to eq(115)
        expect(game.log.map(&:message).last).to eq('b bids 115 L on Short-Term Loan 1')
      end

      it 'rejects a first bid below 105 L' do
        bid_short_term_loan(0, 100)

        expect(game.exception.message).to eq('Bid must be at least 105 L')
      end

      it 'rejects a bid that does not raise the high bid by 5 L' do
        bid_short_term_loan(0, 110)
        bid_short_term_loan(0, 110)

        expect(game.exception.message).to eq('Bid must be at least 115 L')
      end

      it 'rejects a bid that is not a multiple of 5 L' do
        bid_short_term_loan(0, 107)

        expect(game.exception.message).to eq('Bids must be multiples of 5 L')
      end

      it 'has no maximum bid' do
        bid_short_term_loan(0, 5000)

        expect(game.short_term_loan_slots[0].price).to eq(5000)
      end

      it 'pays 100 L per won Short-Term Loan and records the return when all pass' do
        players
        bid_short_term_loan(0, 105)
        bid_short_term_loan(1, 110)
        bid_short_term_loan(1, 115)
        bid_short_term_loan(1, 120)
        pass_all

        expect(players.map(&:cash)).to eq([400, 200, 200])
        expect(players.map(&:short_term_return)).to eq([225, 0, 0])
        expect(game.short_term_loan_slots).to eq([])
        expect(game.log.map(&:message)).to include(
          'a wins 2 Short-Term Loans, receives 200 L and will return 225 L in the next Bank Round',
        )
        expect(game.round).to be_a(Engine::Round::Stock)
      end

      it 'offers a player without loans both Open-Term Loans and a bid on every Short-Term Loan' do
        expect(step.choices.keys).to eq(%w[1 2 3 4 5])
        expect(game.short_term_loan_slots).to all(satisfy { |slot| step.can_bid_short_term_loan_slot?(players[0], slot) })
      end

      it 'lets a player without loans take an Open-Term Loan' do
        take_loans(1)

        expect(game.exception).to be_nil
        expect(players[0].loans.size).to eq(1)
      end

      it 'lets a player without loans lead on a Short-Term Loan' do
        bid_short_term_loan(0, 105)

        expect(game.exception).to be_nil
        expect(game.short_term_loan_slots[0].bidder).to eq(players[0])
      end

      it 'lets a player holding Open-Term Loans bid on Short-Term Loans' do
        take_loans(1)
        game.process_action(Engine::Action::Pass.new(players[1]))
        game.process_action(Engine::Action::Pass.new(players[2]))

        expect(game.short_term_loan_slots).to all(satisfy { |slot| step.can_bid_short_term_loan_slot?(players[0], slot) })
        bid_short_term_loan(0, 105)

        expect(game.exception).to be_nil
        expect(game.short_term_loan_slots[0].bidder).to eq(players[0])
      end

      it 'lets a player leading on a Short-Term Loan take Open-Term Loans' do
        bid_short_term_loan(0, 105)
        game.process_action(Engine::Action::Pass.new(players[1]))
        game.process_action(Engine::Action::Pass.new(players[2]))

        expect(step.choices.keys).to eq(%w[1 2 3 4 5])
        take_loans(1)

        expect(game.exception).to be_nil
        expect(players[0].loans.size).to eq(1)
      end

      it 'lets a player holding Short-Term Loans take Open-Term Loans' do
        players[0].short_term_return = 105

        expect(step.choices.keys).to eq(%w[1 2 3 4 5])
        take_loans(1)

        expect(game.exception).to be_nil
        expect(players[0].loans.size).to eq(1)
      end

      it 'does not let a player outbid their own lead on a Short-Term Loan' do
        bid_short_term_loan(0, 105)
        game.process_action(Engine::Action::Pass.new(players[1]))
        game.process_action(Engine::Action::Pass.new(players[2]))

        expect(step.can_bid_short_term_loan_slot?(players[0], game.short_term_loan_slots[0])).to be(false)
        bid_short_term_loan(0, 110)

        expect(game.exception.message).to eq('a already has the high bid on this Short-Term Loan')
      end

      it 'shows the Short-Term Loans and their total return on the player card' do
        players[0].short_term_loans = 2
        players[0].short_term_return = 230

        expect(game.player_card_extra_rows(players[0])).to eq([['ST Loans 2', '230 L']])
      end

      it 'shows no Short-Term Loans on the player card when none are held' do
        expect(game.player_card_extra_rows(players[0])).to eq([['ST Loans 0', '0 L']])
      end
    end

    it 'sets the prime rate from the bucket holding the last loan taken' do
      take_loans(4)
      expect(game.prime_rate).to eq(5)

      take_loans(1)
      expect(game.prime_rate).to eq(10)

      game.loan_pool.pop(19)
      expect(game.prime_rate).to eq(30)

      game.loan_pool.clear
      expect(game.prime_rate).to eq(50)
    end

    it 'summarises the loan table for the BIO' do
      expect(game.prime_rate_changes).to eq([[:taken, 5, 10]])
      expect(game.loan_table_rows).to eq(
        [[5, 4, 4], [10, 4, 4], [15, 6, 6], [20, 6, 6], [30, 5, 5], [40, 5, 5], [50, 20, 20]]
      )

      take_loans(5)

      expect(game.bio_loans_taken).to eq(5)
      expect(game.prime_rate_changes).to eq([[:repaid, 1, 5], [:taken, 4, 15]])
      expect(game.loan_table_rows).to eq(
        [[5, 0, 4], [10, 3, 4], [15, 6, 6], [20, 6, 6], [30, 5, 5], [40, 5, 5], [50, 20, 20]]
      )

      game.loan_pool.clear

      expect(game.prime_rate_changes).to eq([[:repaid, 20, 40]])
      expect(game.loan_table_rows).to eq(
        [[5, 0, 4], [10, 0, 4], [15, 0, 6], [20, 0, 6], [30, 0, 5], [40, 0, 5], [50, 0, 20]]
      )
    end

    it 'keeps player loans out of the corporate loan views' do
      take_loans(5)

      expect(game.total_loans).to eq(0)
      expect(game.send(:interest_rate)).to be_nil
    end

    it 'caps the loans a player may hold by phase colour' do
      expect(game.voluntary_loan_limit).to eq(5)
      take_loans(3)
      pass_turn
      pass_turn
      expect(step.choices.keys).to eq(%w[1 2])

      take_loans(2)
      expect(step.actions(players[0])).to eq([])
      pass_turn
      pass_turn
      expect(step.actions(players[0])).to eq(%w[choose pass])
      expect(step.choices).to eq({})
    end

    it 'raises and lowers the loan cap with the phase' do
      { 'B' => 7, 'D' => 8, 'F' => 5, 'G' => 10 }.each do |phase, limit|
        advance_to_phase(phase)
        expect(game.voluntary_loan_limit).to eq(limit)
      end
    end

    it 'lists the loan cap of each phase colour' do
      expect(game.phase_loan_limits).to eq(yellow: 5, green: 7, brown: 8, black: 5, gray: 10)
    end

    it 'keeps loans held above a lowered cap but offers no more' do
      advance_to_phase('D')
      take_loans(5)
      pass_turn
      pass_turn
      take_loans(3)
      advance_to_phase('F')

      expect(players[0].loans.size).to eq(8)
      expect(game.player_card_rows(players[0])).to eq(['OT Loans 8/5', '42% 336 L'])
      pass_turn
      pass_turn
      expect(step.actions(players[0])).to eq(%w[choose pass])
      expect(step.choices).to eq({})
    end

    it 'warns the priority deal holder until they take a loan' do
      expect(step.choice_explanation.first).to start_with('Warning: you hold the Priority Deal')

      pass_turn
      expect(step.choice_explanation).to be_nil
    end

    it 'keeps the priority deal while only other players take loans' do
      pass_turn
      take_loans(1)
      take_loans(2)
      expect(game.send(:priority_deal_player)).to eq(players[0])
      expect(step.choice_explanation.first).to start_with('Warning')

      pass_all

      expect(game.round).to be_a(Engine::Round::Stock)
      expect(game.players).to eq(players)
    end

    it 'moves the priority deal once its holder takes a loan' do
      take_loans(1)
      expect(game.send(:priority_deal_player)).to eq(players[1])

      take_loans(1)
      expect(game.send(:priority_deal_player)).to eq(players[2])

      pass_all

      expect(game.round).to be_a(Engine::Round::Stock)
      expect(game.players).to eq([players[2], players[0], players[1]])
      expect(game.current_entity).to eq(players[2])
    end

    it 'shows the corporations and privates available in the upcoming stock round' do
      expect(game.round.g1892ct_view).to eq(:loan_round)
      expect(game.buyable_bank_owned_companies.map(&:sym)).to match_array(%w[ATCo CTCo PhSN 2PT])
      expect(game.stock_round_corporations)
        .to match_array(game.corporations.select { |c| c.ipoed || game.corporation_available?(c) })
      expect(game.stock_round_corporations).to include(game.bio)
    end

    it 'sets the margin from the number of loans a player holds' do
      margins = (0..12).map { |count| game.loan_margin(count) }

      expect(margins).to eq([0, 0, 2, 5, 8, 12, 16, 21, 27, 34, 40, 40, 40])
      expect(game.loan_margin_rows).to eq([[1, 1, 0], [2, 2, 2], [3, 3, 5], [4, 4, 8], [5, 5, 12], [6, 6, 16],
                                           [7, 7, 21], [8, 8, 27], [9, 9, 34], [10, nil, 40]])
      expect(game.player_loan_limit).to eq(10)
    end

    it 'charges every loan of a player the prime rate plus their margin' do
      expect(game.player_card_rows(players[0])).to eq(['OT Loans 0/5', '5% 0 L'])

      take_loans(3)

      expect(game.prime_rate).to eq(5)
      expect(game.player_interest_rate(players[0])).to eq(10)
      expect(game.player_card_rows(players[0])).to eq(['OT Loans 3/5', '10% 30 L'])
    end

    it 'caps the interest rate at 70%' do
      players[1].loans.concat(game.loan_pool.pop(30))
      players[0].loans.concat(game.loan_pool.pop(10))

      expect(game.prime_rate).to eq(50)
      expect(game.player_interest_rate(players[0])).to eq(70)
      expect(game.player_interest_owed(players[0])).to eq(700)
      expect(game.interest_description(players[0])).to eq('10 loans at 50%+40%, capped at 70%')
      expect(game.player_card_rows(players[0])).to eq(['OT Loans 10/5', '70% 700 L'])

      players[0].loans.pop(5)

      expect(game.player_interest_rate(players[0])).to eq(62)
      expect(game.interest_description(players[0])).to eq('5 loans at 50%+12%')
      expect(game.player_card_rows(players[0])).to eq(['OT Loans 5/5', '62% 310 L'])
    end

    it 'projects the interest all players would pay now' do
      expect(game.bio_projected_interest).to eq(0)

      take_loans(3)
      take_loans(1)

      expect(game.prime_rate).to eq(5)
      expect(game.bio_projected_interest).to eq((3 * 10) + (1 * 5))
      expect(game.bio_projected_interest).to eq(players.sum { |player| game.player_interest_owed(player) })
    end

    it 'shows ipoed corporations regardless of phase colour' do
      corporation = game.corporations.reject { |c| game.corporation_available?(c) }.first
      corporation.ipoed = true

      expect(game.stock_round_corporations).to include(corporation)
    end

    it 'continues until all players pass in sequence' do
      pass_turn
      take_loans(1)
      pass_turn
      pass_turn
      expect(game.round).to be_a(Engine::Game::G1892CT::Round::Loan)

      pass_turn
      expect(game.round).to be_a(Engine::Round::Stock)
    end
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

    it 'starts phase F with a wartime 2+2 that rusts the earlier 2+2 and rusts on the 3D+3' do
      trains = described_class::TRAINS.to_h { |train| [train[:name], train] }

      expect(described_class::PHASES.find { |phase| phase[:name] == 'F' }[:on]).to eq('2+2W')
      expect(trains['2+2W'][:distance]).to eq(trains['2+2'][:distance])
      expect(trains['2+2W'].values_at(:price, :num, :rusts_on)).to eq([450, 2, '3D+3'])
      expect(trains['2+2'][:rusts_on]).to eq('2+2W')
      expect(trains).not_to include('4T')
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

    it 'runs two operating rounds in every phase' do
      expect(described_class::PHASES.map { |phase| phase[:operating_rounds] }.uniq).to eq([2])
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
        game.log.map(&:message).grep(/\A-- \w+ Round /)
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

  describe 'train and port privates' do
    let(:player) { game.players.first }
    let(:corporation) { game.corporation_by_id('ENR') }

    def transfer(company, entity)
      company.owner.companies.delete(company) if company.owner.respond_to?(:companies)
      company.owner = entity
      entity.companies << company
    end

    def buy_in_stock_round(sym)
      company = place_company(sym)
      game.close_auctions!
      company
    end

    def sell_to_corporation(company)
      seller = company.owner
      transfer(company, corporation)
      game.after_sell_company(corporation, company, company.value, seller)
    end

    def upcoming_count(name)
      game.depot.upcoming.count { |train| train.name == name }
    end

    it 'gives 2PT a face value of 20 and 3TR a face value of 50, with no revenue' do
      expect(%w[2PT 3TR].map { |sym| [game.company_by_id(sym).value, game.company_by_id(sym).revenue] })
        .to eq([[20, 0], [50, 0]])
    end

    it 'raises ATCo revenue to 30 in Brown phase' do
      company = game.company_by_id('ATCo')
      expect(company.revenue).to eq(10)

      advance_to_phase('D')
      expect(company.revenue).to eq(30)
    end

    it 'closes DALi in Brown phase' do
      advance_to_phase('C')
      expect(game.company_by_id('DALi')).not_to be_closed

      advance_to_phase('D')
      expect(game.company_by_id('DALi')).to be_closed
    end

    it 'adds 10 per port visited to routes of the corporation owning DALi' do
      route = double(corporation: corporation)
      stops = %w[B21 D25 L15 L15 M12].map { |id| double(hex: game.hex_by_id(id)) }
      expect(game.hex_bonus_revenue(route, stops)).to eq(0)

      transfer(game.company_by_id('DALi'), corporation)
      expect(game.hex_bonus_revenue(route, stops)).to eq(30)
    end

    describe 'city privates' do
      def route_to(*hex_ids)
        stops = hex_ids.map { |id| double(hex: game.hex_by_id(id)) }
        double(train: double, connection_hexes: [], halts: nil, node_signatures: [], stops: stops)
      end

      it 'pays the player owner 10 per train with revenue from the city' do
        transfer(game.company_by_id('CTCo'), player)
        cash = player.cash
        game.pay_city_privates!([route_to('D25', 'B21'), route_to('B21'), route_to('D25')])

        expect(player.cash).to eq(cash + 20)
      end

      it 'pays a corporation owner into its treasury' do
        transfer(game.company_by_id('BTLC'), corporation)
        cash = corporation.cash
        game.pay_city_privates!([route_to('M12')])

        expect(corporation.cash).to eq(cash + 10)
      end

      it 'pays each city private for its own city only' do
        transfer(game.company_by_id('CTCo'), player)
        transfer(game.company_by_id('DT&E'), corporation)
        player_cash = player.cash
        corporation_cash = corporation.cash
        game.pay_city_privates!([route_to('P13', 'M12'), route_to('P13')])

        expect(player.cash).to eq(player_cash)
        expect(corporation.cash).to eq(corporation_cash + 20)
      end

      it 'pays nothing for a train that visits the city without taking revenue from it' do
        transfer(game.company_by_id('CTCo'), player)
        cash = player.cash
        cairo = game.hex_by_id('D25').tile.cities.first
        alexandria = game.hex_by_id('B21').tile.cities.first
        route = double(visited_stops: [alexandria, cairo], stops: [alexandria])
        game.pay_city_privates!([route])

        expect(player.cash).to eq(cash)
      end

      it 'pays nothing while the bank owns the private' do
        bank_cash = game.bank.cash
        game.pay_city_privates!([route_to('D25', 'M12', 'P13')])

        expect(game.bank.cash).to eq(bank_cash)
      end

      it 'pays when the operating corporation runs' do
        transfer(game.company_by_id('CTCo'), player)
        cash = player.cash
        round = game.operating_round(1)
        round.routes = [route_to('D25')]
        step = Engine::Game::G1892CT::Step::Dividend.new(game, round)
        allow(game).to receive(:routes_revenue).and_return(30)
        allow(game).to receive(:routes_subsidy).and_return(0)
        corporation.share_price = game.stock_market.par_prices.first
        step.process_dividend(Engine::Action::Dividend.new(corporation, kind: 'withhold'))

        expect(round.routes).to be_empty
        expect(player.cash).to eq(cash + 10)
      end
    end

    it 'closes PhSN in Black phase' do
      advance_to_phase('E')
      expect(game.company_by_id('PhSN')).not_to be_closed

      advance_to_phase('F')
      expect(game.company_by_id('PhSN')).to be_closed
    end

    it 'adds 10 per port visited, including Port Sayid, to routes of the corporation owning PhSN' do
      route = double(corporation: corporation)
      stops = %w[B21 D25 G22 L15 L15 L17 M12].map { |id| double(hex: game.hex_by_id(id)) }
      expect(game.hex_bonus_revenue(route, stops)).to eq(0)

      transfer(game.company_by_id('PhSN'), corporation)
      expect(game.hex_bonus_revenue(route, stops)).to eq(50)
    end

    it 'offers ANCo from Grey phase and never closes it' do
      advance_to_phase('F')
      expect(available_syms).not_to include('ANCo')

      advance_to_phase('G')
      expect(available_syms).to include('ANCo')

      advance_to_phase('I')
      expect(game.company_by_id('ANCo')).not_to be_closed
    end

    it 'adds 10 per port visited, excluding Beirut, to routes of the corporation owning ANCo' do
      route = double(corporation: corporation)
      stops = %w[B21 D25 G22 L15 L15 L17 M12].map { |id| double(hex: game.hex_by_id(id)) }
      expect(game.hex_bonus_revenue(route, stops)).to eq(0)

      transfer(game.company_by_id('ANCo'), corporation)
      expect(game.hex_bonus_revenue(route, stops)).to eq(40)
    end

    it 'pays port bonuses at the ports named in each description' do
      ports = {
        'PhSN' => ['Alexandria', 'Beirut', 'Jaffa', 'Haifa', 'Port Sayid'],
        'DALi' => %w[Alexandria Beirut Jaffa Haifa],
        'ANCo' => ['Alexandria', 'Jaffa', 'Haifa', 'Port Sayid'],
      }

      ports.each do |sym, names|
        company = game.company_by_id(sym)
        hex_names = company.abilities.find { |a| a.type == :hex_bonus }.hexes.map { |id| game.hex_by_id(id).location_name }
        expect(hex_names).to eq(names), sym
        expect(company.desc).to include(names.join(', ')), sym
      end
    end

    it 'keeps the 2P train out of the depot' do
      expect(game.depot.upcoming.map(&:name)).not_to include('2P')
      expect(game.depot.depot_trains.map(&:name)).not_to include('2P')
    end

    it 'turns 2PT held by a corporation into a permanent extra 2P train in Brown phase' do
      company = game.company_by_id('2PT')
      transfer(company, corporation)
      advance_to_phase('C')
      expect(corporation.trains).to be_empty

      advance_to_phase('D')
      train = corporation.trains.first
      expect(company).to be_closed
      expect(train.name).to eq('2P')
      expect(train.rusts_on).to be_nil
      expect(train.extra).to be(true)
      expect(train.buyable).to be(false)
      expect(game.num_corp_trains(corporation)).to eq(0)
    end

    it 'closes 2PT bought by a corporation before Brown phase when Brown phase starts' do
      advance_to_phase('C')
      company = game.company_by_id('2PT')
      transfer(company, player)
      sell_to_corporation(company)
      expect(company).not_to be_closed
      expect(corporation.trains).to be_empty

      advance_to_phase('D')
      expect(company).to be_closed
      expect(corporation.trains.map(&:name)).to eq(['2P'])
    end

    %w[D E F G H I].each do |phase|
      it "closes 2PT bought by a corporation in phase #{phase} and turns it into the 2P train" do
        advance_to_phase(phase)
        company = game.company_by_id('2PT')
        transfer(company, player)
        sell_to_corporation(company)

        expect(company).to be_closed
        expect(corporation.trains.map(&:name)).to eq(['2P'])
      end
    end

    it 'does not let the 2P train satisfy the minimum train requirement' do
      transfer(game.company_by_id('2PT'), corporation)
      advance_to_phase('D')
      allow(game.graph).to receive(:route_info).with(corporation).and_return(route_train_purchase: true)
      expect(corporation.trains.map(&:name)).to eq(['2P'])
      expect(game.must_buy_train?(corporation)).to be(true)

      game.buy_train(corporation, game.depot.depot_trains.first, :free)
      expect(game.must_buy_train?(corporation)).to be(false)
    end

    it 'leaves 2PT held by a player unchanged in Brown phase' do
      transfer(game.company_by_id('2PT'), player)
      advance_to_phase('D')

      expect(game.company_by_id('2PT')).not_to be_closed
    end

    it 'reserves a 3T when a player buys 3TR and delivers it when sold to a corporation' do
      pass_all
      advance_to_phase('B')
      company = buy_in_stock_round('3TR')

      expect(game.reserved_train.name).to eq('3T')
      expect(upcoming_count('3T')).to eq(3)

      sell_to_corporation(company)
      expect(company).to be_closed
      expect(game.reserved_train).to be_nil
      expect(corporation.trains.map(&:name)).to eq(['3T'])
      expect(corporation.cash).to eq(0)
    end

    it 'reserves a 3+1 when no 3T is left' do
      pass_all
      advance_to_phase('B')
      game.depot.upcoming.select { |train| train.name == '3T' }.each { |train| game.depot.remove_train(train) }
      buy_in_stock_round('3TR')

      expect(game.reserved_train.name).to eq('3+1')
      expect(upcoming_count('3+1')).to eq(2)
    end

    it 'holds a reserved 3+1 for the corporation until its phase arrives, without changing phase' do
      pass_all
      advance_to_phase('B')
      game.depot.upcoming.select { |train| train.name == '3T' }.each { |train| game.depot.remove_train(train) }
      company = buy_in_stock_round('3TR')
      reserved = game.reserved_train
      sell_to_corporation(company)

      expect(game.phase.name).to eq('B')
      expect(company).not_to be_closed
      expect(company.owner).to eq(corporation)
      expect(corporation.trains).to be_empty

      advance_to_phase('C')
      expect(corporation.trains).to be_empty

      advance_to_phase('D')
      expect(company).to be_closed
      expect(corporation.trains).to eq([reserved])
    end

    it 'does not change phase when the reserved train is delivered' do
      pass_all
      advance_to_phase('B')
      company = buy_in_stock_round('3TR')
      sell_to_corporation(company)

      expect(game.phase.name).to eq('B')
    end

    def operate_with_full_train_limit
      pass_all
      advance_to_phase('B')
      company = buy_in_stock_round('3TR')
      game.players.each { |p| game.bank.spend(500, p) }
      start_in_stock_round(corporation)
      game.process_action(Engine::Action::Pass.new(game.current_entity)) until game.round.is_a?(Engine::Round::Operating)
      4.times { game.buy_train(corporation, game.depot.upcoming.first, :free) }
      company
    end

    def expect_immediate_discard(company)
      game.process_action(Engine::Action::BuyCompany.new(corporation, company: company, price: company.value))

      expect(corporation.trains.size).to eq(5)
      expect(game.round.active_step).to be_a(Engine::Step::DiscardTrain)
      expect(game.round.active_step.actions(corporation)).to eq(%w[discard_train])
    end

    it 'makes a corporation pushed over its train limit by 3TR at the start of its turn discard immediately' do
      company = operate_with_full_train_limit
      expect(game.round.active_step).to be_a(Engine::Step::Track)

      expect_immediate_discard(company)
    end

    it 'makes a corporation pushed over its train limit by 3TR at the end of its turn discard immediately' do
      company = operate_with_full_train_limit
      game.process_action(Engine::Action::Pass.new(corporation))
      expect(game.round.active_step).to be_a(Engine::Step::BuyCompany)
      expect(game.round.active_step).to eq(game.round.steps.last)

      expect_immediate_discard(company)
    end

    it 'closes 3TR in Brown phase if no player bought it' do
      advance_to_phase('D')

      expect(game.company_by_id('3TR')).to be_closed
    end

    it 'keeps 3TR held by a player open in Brown phase' do
      pass_all
      advance_to_phase('B')
      buy_in_stock_round('3TR')
      advance_to_phase('D')

      expect(game.company_by_id('3TR')).not_to be_closed
    end

    it 'closes 3TR when its reserved train rusts' do
      pass_all
      advance_to_phase('B')
      company = buy_in_stock_round('3TR')
      reserved = game.reserved_train
      rusting = game.depot.trains.find { |train| train.name == '2D+2' }
      game.rust_trains!(rusting, corporation)

      expect(reserved.rusted).to be(true)
      expect(company).to be_closed
      expect(game.reserved_train).to be_nil
    end

    it 'lets corporations buy privates in operating rounds only' do
      expect(described_class::PHASES.map { |phase| phase[:status] }.uniq).to eq([%w[can_buy_companies]])
    end
  end

  [
    { sym: 'SD&O', terrain: 'swamp', hex: 'D19', cost: 50, other_hex: 'K22' },
    { sym: 'Mt&B', terrain: 'mountain', hex: 'J27', cost: 40, other_hex: 'D19' },
  ].each do |terrain_private|
    sym, terrain, hex, cost, other_hex = terrain_private.values_at(:sym, :terrain, :hex, :cost, :other_hex)

    describe sym do
      let(:company) { game.company_by_id(sym) }
      let(:builder) { game.corporation_by_id('ENR') }
      let(:other_corporation) { game.corporation_by_id('DHR') }
      let(:player) { game.players.first }

      def give(entity)
        company.owner.companies.delete(company) if company.owner.respond_to?(:companies)
        company.owner = entity
        entity.companies << company
      end

      def build(tile_name, hex_id)
        tile = game.tiles.find { |t| t.name == tile_name }
        action = Engine::Action::LayTile.new(builder, tile: tile, hex: game.hex_by_id(hex_id), rotation: 0)
        game.instance_variable_set(:@loading, true)
        Engine::Game::G1892CT::Step::Track.new(game, game.round).lay_tile(action)
      ensure
        game.instance_variable_set(:@loading, false)
      end

      before { game.bank.spend(500, builder) }

      it 'has a face value of 20 and revenue of 10' do
        expect([company.value, company.revenue]).to eq([20, 10])
      end

      it "pays its player owner 10 for a yellow tile built on a #{terrain}, while the builder pays the full cost" do
        give(player)
        cash = [player.cash, builder.cash]
        build('9', hex)

        expect([player.cash, builder.cash]).to eq([cash[0] + 10, cash[1] - cost])
      end

      it "pays its corporation owner 10 when another corporation builds on a #{terrain}" do
        give(other_corporation)
        cash = other_corporation.cash
        build('9', hex)

        expect(other_corporation.cash).to eq(cash + 10)
      end

      it "pays its corporation owner 10 when it builds on a #{terrain} itself" do
        give(builder)
        cash = builder.cash
        build('9', hex)

        expect(builder.cash).to eq(cash - cost + 10)
      end

      it 'pays nobody while the bank holds it' do
        cash = (game.players + [other_corporation]).map(&:cash)
        build('9', hex)

        expect((game.players + [other_corporation]).map(&:cash)).to eq(cash)
        expect(game.log.map(&:message).grep(/earns/)).to be_empty
      end

      it "pays nothing for a build on a hex without #{terrain}" do
        give(player)
        cash = player.cash
        build('9', other_hex)

        expect(player.cash).to eq(cash)
      end

      it "pays nothing for an upgrade on a #{terrain} hex" do
        give(player)
        build('9', hex)
        advance_to_phase('B')
        cash = player.cash
        build('18', hex)

        expect(player.cash).to eq(cash)
      end
    end
  end

  describe 'river and ridge borders' do
    let(:builder) { game.corporation_by_id('ENR') }
    let(:player) { game.players.first }
    let(:mtb) { game.company_by_id('Mt&B') }

    def build(tile_name, hex_id, rotation)
      tile = game.tiles.find { |t| t.name == tile_name }
      action = Engine::Action::LayTile.new(builder, tile: tile, hex: game.hex_by_id(hex_id), rotation: rotation)
      game.instance_variable_set(:@loading, true)
      Engine::Game::G1892CT::Step::Track.new(game, game.round).lay_tile(action)
    ensure
      game.instance_variable_set(:@loading, false)
    end

    def give_mtb_to(entity)
      mtb.owner.companies.delete(mtb) if mtb.owner.respond_to?(:companies)
      mtb.owner = entity
      entity.companies << mtb
    end

    before { game.bank.spend(500, builder) }

    it 'declares every border on both hexes with the same type and cost' do
      game.hexes.each do |hex|
        hex.tile.borders.each do |border|
          neighbor = hex.all_neighbors[border.edge]
          mirror = neighbor.tile.borders.find { |b| b.edge == hex.invert(border.edge) }

          expect([mirror&.type, mirror&.cost]).to eq([border.type, border.cost]), "#{hex.id} edge #{border.edge}"
        end
      end
    end

    it 'blocks crossings at rivers and the canal' do
      { 'M18' => [4, 'N17'], 'G22' => [5, 'H23'], 'N9' => [0, 'N11'] }.each do |hex_id, (edge, neighbor_id)|
        hex = game.hex_by_id(hex_id)

        expect(hex.all_neighbors[edge].id).to eq(neighbor_id)
        expect(hex.neighbors[edge]).to be_nil
      end
    end

    it 'draws sea offboards blue and land offboards red' do
      offboards = game.hexes.reject { |hex| hex.tile.offboards.empty? }.group_by { |hex| hex.tile.color }

      expect(offboards.transform_values { |hexes| hexes.map(&:id).sort }).to eq(
        blue: %w[B19 G20 G26 I20 J19 K14 K16 L11 L27 M6 M8],
        red: %w[A22 D31 P27 P3],
      )
    end

    it 'gives the red home cities phased revenue' do
      revenues = %w[N3 P13].to_h { |id| [id, game.hex_by_id(id).tile.cities.map(&:revenue)] }

      expect(revenues).to eq(
        'N3' => [{ yellow: 20, green: 30, brown: 40, black: 30 }],
        'P13' => [{ yellow: 30, green: 40, brown: 50 }],
      )
      expect(game.hex_by_id('P13').tile.cities.first.slots).to eq(2)
    end

    it 'adds plain sea hexes that no land hex can build towards' do
      sea = game.hexes.select { |hex| hex.tile.color == :blue && hex.tile.offboards.empty? }

      expect(sea.size).to eq(52)
      expect(sea.map { |hex| hex.tile.paths }.uniq).to eq([[]])
      expect(game.hexes.flat_map { |hex| hex.neighbors.values } & sea).to be_empty
    end

    it 'leaves the terrain legend hexes and the removed sea hexes off the map' do
      expect(%w[B7 B9 B11 M2 J31 K32].map { |id| game.hex_by_id(id) }).to all(be_nil)
    end

    it 'keys offboard revenues by the phase colours, black before gray' do
      phase_colors = described_class::PHASES.flat_map { |phase| phase[:tiles] }.uniq
      offboards = game.hexes.flat_map { |hex| hex.tile.offboards }

      expect(offboards.flat_map { |offboard| offboard.revenue.keys }.uniq - phase_colors).to be_empty
      expect(game.hex_by_id('K14').tile.offboards.first.revenue).to eq(yellow: 30, brown: 40, black: 20, gray: 50)
    end

    it 'shows no port icons' do
      expect(game.hexes.flat_map { |hex| hex.tile.icons.map(&:name) }).not_to include('port')
    end

    it 'prints track from the coastal cities and O26 towards their neighbours' do
      { 'L17' => 2, 'L15' => 2, 'O26' => 5 }.each do |hex_id, edge|
        expect(game.hex_by_id(hex_id).tile.paths.flat_map(&:exits)).to eq([edge])
      end
    end

    it 'keeps the printed track when a tile is laid over it' do
      track = Engine::Game::G1892CT::Step::Track.new(game, game.round)
      hex = game.hex_by_id('L17')
      tile = game.tiles.find { |t| t.name == '57' }

      tile.rotate!(2)
      expect(track.old_paths_maintained?(hex, tile)).to be(true)
      tile.rotate!(0)
      expect(track.old_paths_maintained?(hex, tile)).to be(false)
    end

    it 'marks the Hama-Homs link with stubs but no track' do
      hexes = %w[P7 P9].map { |id| game.hex_by_id(id).tile }

      expect(hexes.map { |tile| tile.stubs.map(&:edge) }).to eq([[0], [3]])
      expect(hexes.flat_map(&:paths)).to be_empty
    end

    it 'prints track from edge 1 to the Suez town, worth 10' do
      suez = game.hex_by_id('G24').tile

      expect(suez.stubs).to be_empty
      expect(suez.exits).to eq([1])
      expect(suez.towns.map(&:max_revenue)).to eq([10])
    end

    it 'keeps the Suez track when a tile is laid over it' do
      track = Engine::Game::G1892CT::Step::Track.new(game, game.round)
      hex = game.hex_by_id('G24')
      tile = game.tiles.find { |t| t.name == '4' }

      tile.rotate!(1)
      expect(track.old_paths_maintained?(hex, tile)).to be(true)
      tile.rotate!(0)
      expect(track.old_paths_maintained?(hex, tile)).to be(false)
    end

    it 'requires a tile laid on a stubbed hex to exit through its stubs' do
      { 'P7' => ['57', 0, 1], 'P9' => ['57', 0, 1] }.each do |hex_id, (name, legal, illegal)|
        hex = game.hex_by_id(hex_id)
        tile = game.tiles.find { |t| t.name == name }

        tile.rotate!(legal)
        expect(game.legal_tile_rotation?(nil, hex, tile)).to be(true), hex_id
        tile.rotate!(illegal)
        expect(game.legal_tile_rotation?(nil, hex, tile)).to be(false), hex_id
      end
    end

    it 'prints Alexandria on a white hex with its city, Z label and track' do
      tile = game.hex_by_id('B21').tile

      expect([tile.color, tile.label.to_s, tile.cities.first.revenue[:yellow], tile.exits]).to eq([:white, 'Z', 20, [5]])
    end

    it 'makes the grey desert hexes uncrossable and unbuildable' do
      %w[I28 J29 K30 M28 N29 O28 O30].each do |hex_id|
        hex = game.hex_by_id(hex_id)

        expect([hex.tile.color, hex.tile.paths]).to eq([:gray, []])
        expect(game.tiles.uniq(&:name).none? { |tile| game.upgrades_to?(hex.tile, tile) }).to be(true)
      end
    end

    it 'colours every uncrossable edge blue' do
      borders = game.hexes.flat_map { |hex| hex.tile.borders }.select { |b| b.type == :impassable }

      expect(borders.size).to eq(28)
      expect(borders.map(&:color).uniq).to eq([:blue])
    end

    it 'charges 40 for crossing a river bridge once track reaches it from both sides' do
      cash = builder.cash
      build('6', 'N9', 3)

      expect(builder.cash).to eq(cash)

      cash = builder.cash
      build('9', 'N7', 0)

      expect(builder.cash).to eq(cash - 40)
      expect(game.hex_by_id('N7').tile.borders.map(&:edge)).to eq([4])
    end

    it 'charges 40 for crossing a ridge tunnel' do
      build('9', 'O18', 1)
      cash = builder.cash
      build('7', 'N19', 3)

      expect(builder.cash).to eq(cash - 40)
    end

    it 'pays the Mt&B owner for the tile that completes the crossing, not the first one' do
      give_mtb_to(player)
      cash = player.cash
      build('9', 'N7', 0)

      expect(player.cash).to eq(cash)

      build('6', 'N9', 3)

      expect(player.cash).to eq(cash + 10)
    end

    it 'pays the Mt&B owner 10 for a river bridge crossing' do
      give_mtb_to(player)
      build('6', 'N9', 3)
      cash = player.cash
      build('9', 'N7', 0)

      expect(player.cash).to eq(cash + 10)
    end

    it 'pays the Mt&B owner 10 for a ridge tunnel crossing' do
      give_mtb_to(player)
      build('9', 'O18', 1)
      cash = player.cash
      build('7', 'N19', 3)

      expect(player.cash).to eq(cash + 10)
    end

    it 'pays the Mt&B owner nothing for track that does not cross a bridge' do
      give_mtb_to(player)
      cash = player.cash
      build('6', 'N9', 3)

      expect(player.cash).to eq(cash)
    end
  end

  [
    {
      sym: 'CdCS',
      hex: 'G22',
      phase: 'B',
      crossings: { 'CTS1' => [[1, 4]], 'CTS2' => [[2, 4]] },
      uncrossings: { 'CTS1' => [[0, 3], [2, 5]], 'CTS2' => [[1, 5]] },
    },
  ].each do |bridge|
    sym, bridge_hex, phase, crossings, uncrossings = bridge.values_at(:sym, :hex, :phase, :crossings, :uncrossings)

    describe sym do
      let(:company) { game.company_by_id(sym) }
      let(:hex) { game.hex_by_id(bridge_hex) }
      let(:purchase_build_step_class) { Engine::Game::G1892CT::Step::PurchaseBuild }

      def track_step
        Engine::Step::Track.new(game, game.round)
      end

      def blocker
        track_step.ability_blocking_hex(game.corporation_by_id('ENR'), hex)&.owner
      end

      def win_company(phase)
        pass_all
        advance_to_phase(phase)
        place_company(company.sym)
        pass_turn until game.round.active_step.is_a?(purchase_build_step_class)
        company.owner
      end

      def bridge_tile(name)
        game.tiles.find { |tile| tile.name == name }
      end

      def legal_exits(tile_name)
        tile = bridge_tile(tile_name)
        step = game.round.active_step
        (0..5).select { |rotation| tile.rotate!(rotation) && step.legal_tile_rotation?(company, hex, tile) }
          .map { |rotation| tile.rotate!(rotation).exits.sort }.uniq.sort
      end

      def rotation_for(tile_name, exits)
        (0..5).find { |rotation| bridge_tile(tile_name).rotate!(rotation).exits.sort == exits }
      end

      def lay_bridge(tile_name, rotation)
        action = Engine::Action::LayTile.new(company, tile: bridge_tile(tile_name), hex: hex, rotation: rotation)
        game.process_action(action)
        raise game.exception if game.exception
      end

      it 'has a face value of 100 and no revenue' do
        expect([company.value, company.revenue]).to eq([100, 0])
      end

      it 'blocks its hex while the bank owns it' do
        expect(company.owner).to eq(game.bank)
        expect(blocker).to eq(company)
      end

      it 'makes the auction winner build the bridge before the round goes on, with no pass' do
        winner = win_company(phase)
        step = game.round.active_step

        expect(winner).to be_a(Engine::Player)
        expect(step.active_entities).to eq([company])
        expect(step.actions(company)).to eq(%w[lay_tile])
        expect(step.potential_tiles(company, hex).map(&:name)).to match_array(crossings.keys)
      end

      it 'keeps its hex blocked for corporations until the bridge is built' do
        win_company(phase)

        expect(blocker).to eq(company)
      end

      it 'allows only rotations that cross the canal' do
        win_company(phase)

        expect(crossings.keys.to_h { |tile_name| [tile_name, legal_exits(tile_name)] }).to eq(crossings)
      end

      uncrossings.each do |tile_name, tile_uncrossings|
        tile_uncrossings.each do |exits|
          it "rejects tile ##{tile_name} with exits #{exits}, which does not cross the canal" do
            win_company(phase)

            expect { lay_bridge(tile_name, rotation_for(tile_name, exits)) }
              .to raise_error(Engine::GameError, /not legally rotated/)
          end
        end
      end

      crossings.each do |tile_name, tile_crossings|
        it "builds tile ##{tile_name} for free, pays 50 to the winner and closes" do
          winner = win_company(phase)
          cash = winner.cash
          lay_bridge(tile_name, rotation_for(tile_name, tile_crossings.first))

          expect(hex.tile.name).to eq(tile_name)
          expect(winner.cash).to eq(cash + 50)
          expect(company).to be_closed
          expect(blocker).to be_nil
          expect(game.round.active_step).not_to be_a(purchase_build_step_class)
        end
      end
    end
  end

  describe 'Z and K tiles' do
    def tile(name)
      game.tiles.find { |t| t.name == name }
    end

    {
      '291' => [:yellow, 'Z', 40, 1],
      '292' => [:yellow, 'Z', 40, 1],
      '293' => [:yellow, 'Z', 40, 1],
      '294' => [:green, 'Z', 50, 2],
      '295' => [:green, 'Z', 50, 2],
      '296' => [:green, 'Z', 50, 2],
      '297' => [:brown, 'Z', 60, 3],
      '290' => [:gray, 'Z', 70, 3],
      'CTC1' => [:yellow, 'C', 20, 1],
      'CTC2' => [:yellow, 'C', 20, 1],
      'CTC3' => [:green, 'C', 40, 1],
      'CTC4' => [:brown, 'C', 60, 2],
      'CTC5' => [:gray, 'C', 80, 3],
      'CTH1' => [:yellow, 'H', 20, 2],
      'CTH2' => [:yellow, 'H', 20, 2],
      'CTH3' => [:green, 'H', 30, 2],
      'CTH4' => [:green, 'H', 30, 2],
      'CTH5' => [:brown, 'H', 50, 3],
      'CTH6' => [:gray, 'H', 70, 3],
      'CTK1' => [:yellow, 'K', 20, 1],
      'CTK2' => [:brown, 'K', 50, 2],
      'CTY1' => [:green, 'Y', 40, 2],
      'CTY2' => [:brown, 'Y', 50, 1],
      '801' => [:brown, 'Y', 50, 2],
      '588' => [:gray, 'K', 60, 2],
    }.each do |name, (color, label, revenue, slots)|
      it "defines ##{name} as a #{color} #{label} city at #{revenue} with #{slots} slot(s)" do
        city_tile = tile(name)

        expect(city_tile.color).to eq(color)
        expect(city_tile.label.to_s).to eq(label)
        expect(city_tile.cities.map { |c| [c.revenue[color], c.slots] }).to eq([[revenue, slots]])
      end
    end

    it 'uses core #148 for the brown 5-exit town and defines two gray X towns as #838' do
      expect(game.tiles.count { |t| t.name == '148' }).to eq(1)
      expect(tile('148').color).to eq(:brown)
      expect(game.tiles.count { |t| t.name == '838' }).to eq(2)
      expect(tile('838').color).to eq(:gray)
      expect(tile('838').towns.map { |t| t.revenue[:gray] }).to eq([20])
      expect(tile('838').exits.sort).to eq([0, 1, 3, 4])
    end

    it 'lets Alexandria take each yellow Z tile' do
      alexandria = game.hex_by_id('B21').tile

      expect(%w[291 292 293].map { |name| game.upgrades_to?(alexandria, tile(name)) }).to all(be(true))
    end

    it 'chains Z upgrades from yellow to gray' do
      expect(%w[294 295 296 908].map { |name| game.upgrades_to?(tile('291'), tile(name)) }).to all(be(true))
      expect(%w[297 909].map { |name| game.upgrades_to?(tile('294'), tile(name)) }).to all(be(true))
      expect(%w[297 909].map { |name| game.upgrades_to?(tile(name), tile('290')) }).to all(be(true))
    end

    it 'lets Jerusalem take yellow CTK1 only along its open edges' do
      jerusalem = game.hex_by_id('M18')
      ctk1 = tile('CTK1')
      open_exits = (0..5).map { |r| ctk1.rotate!(r).exits.sort }.uniq.select { |exits| (exits - jerusalem.neighbors.keys).empty? }

      expect(game.upgrades_to?(jerusalem.tile, ctk1)).to be(true)
      expect(open_exits).to eq([[0, 2], [1, 3]])
    end

    it 'chains K upgrades from yellow CTK1 to green' do
      expect(%w[236 237 238].map { |name| game.upgrades_to?(tile('CTK1'), tile(name)) }).to all(be(true))
    end

    it 'chains K upgrades from green through brown CTK2 to gray' do
      expect(%w[236 237 238].map { |name| game.upgrades_to?(tile(name), tile('CTK2')) }).to all(be(true))
      expect(game.upgrades_to?(tile('CTK2'), tile('588'))).to be(true)
      expect(tile('CTK2').exits.sort).to eq(tile('588').exits.sort)
    end

    it 'lets each Haifa tile fit only along its open edges and keep the printed track' do
      haifa = game.hex_by_id('L15')
      fitting = %w[CTH1 CTH2 CTH3 CTH4 CTH5 CTH6].to_h do |name|
        haifa_tile = tile(name)
        exit_sets = (0..5).map { |r| haifa_tile.rotate!(r).exits.sort }.uniq
        [name, exit_sets.select { |exits| (exits - haifa.neighbors.keys).empty? && exits.include?(2) }]
      end

      expect(fitting).to eq(
        'CTH1' => [[2, 4], [0, 2]],
        'CTH2' => [[2, 5]],
        'CTH3' => [[2, 4, 5]],
        'CTH4' => [[0, 2, 5]],
        'CTH5' => [[0, 2, 4, 5]],
        'CTH6' => [[0, 2, 4, 5]],
      )
    end

    it 'copies #4, #58, #141, #142 and #143 as S towns, with a brown K town at 20' do
      copies = { 'CTS1' => '4', 'CTS2' => '58', 'CTS3' => '141', 'CTS4' => '142', 'CTS5' => '143' }

      copies.each do |name, core|
        s_tile = tile(name)
        expect([s_tile.label.to_s, s_tile.exits.sort]).to eq(['S', Engine::Tile.for(core).exits.sort]), name
      end
      expect([tile('CTS6').color, tile('CTS6').exits.sort]).to eq([:brown, [0, 1, 2, 3]])
      expect(tile('CTS6').towns.map { |t| t.revenue[:brown] }).to eq([20])
      expect(%w[CTS1 CTS2 CTS3 CTS4 CTS5 CTS6].map { |name| game.tiles.count { |t| t.name == name } })
        .to eq([1, 2, 1, 2, 1, 1])
    end

    it 'labels Port Sayid and Suez S' do
      expect(%w[G22 G24].map { |id| game.hex_by_id(id).tile.label.to_s }).to eq(%w[S S])
    end

    it 'puts the Suez label in the bottom right corner, leaving the left corner to the DLEg blocker' do
      expect(game.hex_by_id('G24').tile.labels.map(&:loc)).to eq(['5.5'])
    end

    it 'chains S upgrades from yellow to brown' do
      port_sayid = game.hex_by_id('G22').tile

      expect(%w[CTS1 CTS2].map { |name| game.upgrades_to?(port_sayid, tile(name)) }).to all(be(true))
      expect(%w[4 58].map { |name| game.upgrades_to?(port_sayid, tile(name)) }).to all(be(false))
      %w[CTS1 CTS2].product(%w[CTS3 CTS4]).push(%w[CTS2 CTS5]).each do |from, to|
        expect(game.upgrades_to?(tile(from), tile(to))).to be(true), "#{from}->#{to}"
      end
      expect(game.upgrades_to?(tile('CTS1'), tile('CTS5'))).to be(false)
      %w[CTS3 CTS4 CTS5].each { |name| expect(game.upgrades_to?(tile(name), tile('CTS6'))).to be(true), name }
    end

    it 'chains C upgrades from yellow to gray' do
      cairo = game.hex_by_id('D25').tile

      expect(%w[CTC1 CTC2].map { |name| game.upgrades_to?(cairo, tile(name)) }).to all(be(true))
      expect(%w[CTC1 CTC2].map { |name| game.upgrades_to?(tile(name), tile('CTC3')) }).to all(be(true))
      expect(game.upgrades_to?(tile('CTC3'), tile('CTC4'))).to be(true)
      expect(game.upgrades_to?(tile('CTC4'), tile('CTC5'))).to be(true)
    end

    it 'gives brown and gray Cairo five exits' do
      expect(%w[CTC4 CTC5].map { |name| tile(name).exits.sort }).to all(eq([1, 2, 3, 4, 5]))
    end

    it 'chains H upgrades from yellow to gray' do
      haifa = game.hex_by_id('L15').tile

      expect(%w[CTH1 CTH2].map { |name| game.upgrades_to?(haifa, tile(name)) }).to all(be(true))
      expect(%w[CTH3 CTH4].map { |name| game.upgrades_to?(tile('CTH1'), tile(name)) }).to all(be(true))
      expect(%w[CTH3 CTH4].map { |name| game.upgrades_to?(tile('CTH2'), tile(name)) }).to all(be(true))
      expect(%w[CTH3 CTH4].map { |name| game.upgrades_to?(tile(name), tile('CTH5')) }).to all(be(true))
      expect(game.upgrades_to?(tile('CTH5'), tile('CTH6'))).to be(true)
    end

    it 'upgrades Beirut through green CTY1 with two slots' do
      beirut = game.hex_by_id('M12')
      cty1 = tile('CTY1')
      exit_sets = (0..5).map { |r| cty1.rotate!(r).exits.sort }.uniq

      expect(game.upgrades_to?(tile('202'), cty1)).to be(true)
      expect(exit_sets.select { |exits| (exits - beirut.neighbors.keys).empty? }).to eq([[0, 2, 4]])
    end

    it 'upgrades Beirut from green 579 to brown CTY2 on the same exits' do
      expect(game.upgrades_to?(tile('579'), tile('CTY2'))).to be(true)
      expect(tile('CTY2').exits.sort).to eq(tile('579').exits.sort)
    end

    it 'does not let blocking CTY2 replace the two-slot CTY1' do
      expect(game.upgrades_to?(tile('CTY1'), tile('CTY2'))).to be(false)
    end

    it 'finds CTY1 -> CTY2 as the only upgrade in the tile set that would lose city slots' do
      losing = game.tiles.uniq(&:name).combination(2).flat_map { |a, b| [[a, b], [b, a]] }.select do |from, to|
        Engine::Tile::COLORS.index(to.color) == Engine::Tile::COLORS.index(from.color) + 1 &&
          from.label == to.label && !from.cities.empty? && !to.cities.empty? &&
          (0..5).any? { |r| (from.exits - to.exits.map { |e| (e + r) % 6 }).empty? } &&
          game.loses_city_slots?(from, to)
      end

      expect(losing.map { |from, to| "#{from.name}->#{to.name}" }).to eq(['CTY1->CTY2'])
    end

    it 'upgrades Amman from green 207 to brown 801' do
      amman = game.hex_by_id('N17')
      brown = tile('801')
      exit_sets = (0..5).map { |r| brown.rotate!(r).exits.sort }.uniq

      expect(game.upgrades_to?(tile('207'), brown)).to be(true)
      expect(exit_sets.select { |exits| (exits - amman.neighbors.keys).empty? }).to eq([[0, 3, 4, 5]])
    end

    it 'has no OO tiles' do
      expect(game.tiles.map(&:label).compact.map(&:to_s)).not_to include('OO')
    end
  end

  describe 'Cairo and Haifa upgrade costs' do
    let(:builder) { game.corporation_by_id('ENR') }
    let(:player) { game.players.first }
    let(:mtb) { game.company_by_id('Mt&B') }

    def build(tile_name, hex_id)
      tile = game.tiles.find { |t| t.name == tile_name }
      action = Engine::Action::LayTile.new(builder, tile: tile, hex: game.hex_by_id(hex_id), rotation: 0)
      game.instance_variable_set(:@loading, true)
      Engine::Game::G1892CT::Step::Track.new(game, game.round).lay_tile(action)
    ensure
      game.instance_variable_set(:@loading, false)
    end

    def cost_of(tile_name, hex_id)
      cash = builder.cash
      build(tile_name, hex_id)
      cash - builder.cash
    end

    before do
      game.bank.spend(500, builder)
      mtb.owner.companies.delete(mtb) if mtb.owner.respond_to?(:companies)
      mtb.owner = player
      player.companies << mtb
    end

    it 'charges the hex cost, then 40 per Cairo upgrade and 50 from brown to gray, without paying Mt&B' do
      cash = player.cash

      expect(%w[CTC1 CTC3 CTC4 CTC5].map { |name| cost_of(name, 'D25') }).to eq([30, 40, 40, 50])
      expect(player.cash).to eq(cash)
    end

    it 'charges 40 per Haifa lay and pays Mt&B 10 for each one as a mountain cost' do
      cash = player.cash

      expect(%w[CTH1 CTH3 CTH5 CTH6].map { |name| cost_of(name, 'L15') }).to eq([40, 40, 40, 40])
      expect(player.cash).to eq(cash + 40)
    end
  end

  describe 'DLEg' do
    let(:company) { game.company_by_id('DLEg') }
    let(:suez) { game.hex_by_id('G24') }

    def blocker
      Engine::Step::Track.new(game, game.round).ability_blocking_hex(game.corporation_by_id('ENR'), suez)&.owner
    end

    def win_dleg
      pass_all
      advance_to_phase('D')
      winner = game.current_entity
      cash = winner.cash
      place_company('DLEg')
      pass_turn until company.closed?
      [winner, cash]
    end

    it 'has a face value of 100 and no revenue' do
      expect([company.value, company.revenue]).to eq([100, 0])
    end

    it 'blocks Suez while the bank owns it' do
      expect(company.owner).to eq(game.bank)
      expect(blocker).to eq(company)
    end

    it 'has the town of Suez until the bridge is built' do
      expect(suez.tile.towns.size).to eq(1)
      expect(suez.location_name).to eq('Suez')
    end

    it 'builds tile CTS2 from F25 to H25 on Suez when a player wins it, refunds 50 and closes' do
      winner, cash = win_dleg

      expect(suez.tile.name).to eq('CTS2')
      expect(suez.tile.exits.sort).to eq([1, 5])
      expect(suez.neighbors.values_at(1, 5).map(&:id)).to eq(%w[F25 H25])
      expect(winner.cash).to eq(cash - 100 + 50)
      expect(company).to be_closed
      expect(blocker).to be_nil
      expect(game.round.active_step).not_to be_a(Engine::Game::G1892CT::Step::PurchaseBuild)
    end
  end

  describe 'SSSC' do
    let(:company) { game.company_by_id('SSSC') }
    let(:abu_rudeis) { game.hex_by_id('H25') }
    let(:corporation) { game.corporation_by_id('ENR') }

    def blocker
      Engine::Step::Track.new(game, game.round).ability_blocking_hex(corporation, abu_rudeis)&.owner
    end

    def win_sssc
      pass_all
      advance_to_phase('D')
      winner = game.current_entity
      place_company('SSSC')
      pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::PurchaseBuild)
      winner
    end

    def lay_city(tile_name)
      step = game.round.active_step
      tile = game.tiles.find { |t| t.name == tile_name }
      rotation = (0..5).find { |r| tile.rotate!(r) && step.legal_tile_rotation?(company, abu_rudeis, tile) }
      game.process_action(Engine::Action::LayTile.new(company, tile: tile, hex: abu_rudeis, rotation: rotation))
      raise game.exception if game.exception
    end

    it 'has a face value of 50 and no revenue' do
      expect([company.value, company.revenue]).to eq([50, 0])
    end

    it 'blocks Abu Rudeis while the bank owns it' do
      expect(company.owner).to eq(game.bank)
      expect(blocker).to eq(company)
    end

    it 'makes the auction winner lay a yellow city tile, with no pass' do
      winner = win_sssc
      step = game.round.active_step

      expect(company.owner).to eq(winner)
      expect(step.actions(company)).to eq(%w[lay_tile])
      expect(step.potential_tiles(company, abu_rudeis).map(&:name)).to match_array(%w[6 57 115])
      expect(blocker).to eq(company)
    end

    %w[6 57 115].each do |tile_name|
      it "lays tile ##{tile_name} for free with the Oil Fields token in its slot, then closes" do
        winner = win_sssc
        cash = winner.cash
        lay_city(tile_name)
        city = abu_rudeis.tile.cities.first

        expect(abu_rudeis.tile.name).to eq(tile_name)
        expect(city.tokens.map { |token| token&.type }).to eq([:neutral])
        expect(winner.cash).to eq(cash)
        expect(company).to be_closed
        expect(blocker).to be_nil
      end
    end

    it 'lets routes run through the Oil Fields city but leaves no slot for a station token' do
      win_sssc
      lay_city('57')
      city = abu_rudeis.tile.cities.first

      expect(city.blocks?(corporation)).to be(false)
      expect(city.tokenable?(corporation)).to be(false)
    end

    describe 'upgrading the Oil Fields city' do
      let(:green) { game.tiles.find { |t| t.name == '15' } }
      let(:track) { Engine::Game::G1892CT::Step::Track.new(game, game.round) }

      before do
        win_sssc
        lay_city('57')
        game.bank.spend(100, corporation)
        allow(track).to receive(:hex_neighbors).and_return((0..5).to_a)
        allow(track).to receive(:check_track_restrictions!)
      end

      def upgrade(rotation)
        green.rotate!(rotation)
        track.lay_tile(Engine::Action::LayTile.new(corporation, tile: green, hex: abu_rudeis, rotation: rotation))
      end

      def rotations(keeping_exits:)
        (0..5).select do |r|
          green.rotate!(r)
          next false unless green.exits.all? { |edge| abu_rudeis.neighbors[edge] }

          (abu_rudeis.tile.exits - green.exits).empty? == keeping_exits
        end
      end

      it 'keeps the Oil Fields token and the Oil Bonus' do
        upgrade(rotations(keeping_exits: true).first)
        city = abu_rudeis.tile.cities.first
        route = double('route', stops: [city])

        expect(abu_rudeis.tile.name).to eq('15')
        expect(city.tokens.compact.map(&:type)).to eq([:neutral])
        expect(game.oil_route_set([route])).to eq([route])
      end

      it 'rejects a rotation that drops the existing track, even with every exit facing land' do
        rotation = rotations(keeping_exits: false).first

        expect { upgrade(rotation) }.to raise_error(Engine::GameError, /not legally rotated/)
        expect(abu_rudeis.tile.name).to eq('57')
      end
    end
  end

  shared_context 'ENR track from Abu Rudeis to Cairo' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:trains) { game.depot.upcoming.select { |train| train.name == '3T' }.take(2) }

    def stop(hex_id)
      tile = game.hex_by_id(hex_id).tile
      (tile.cities + tile.towns + tile.offboards).first
    end

    def lay(hex_id, name, rotation)
      hex = game.hex_by_id(hex_id)
      tile = game.tiles.find { |t| t.name == name }
      tile.rotate!(rotation)
      game.update_tile_lists(tile, hex.tile)
      hex.lay(tile)
    end

    def real_route(train, routes, *hex_ids)
      Engine::Route.new(game, game.phase, train, routes: routes).tap do |route|
        hex_ids.each { |hex_id| route.touch_node(stop(hex_id)) }
      end
    end

    def linked_routes
      routes = []
      routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
      routes << real_route(trains[1], routes, 'F23', 'E24', 'D25')
    end

    before do
      lay('H25', '57', 2)
      lay('G24', '4', 2)
      lay('F23', '6', 5)
      lay('E24', '4', 1)
      lay('D25', '57', 1)
      game.graph.clear
      stop('F23').place_token(corporation, corporation.tokens.first, free: true, check_tokenable: false)
      trains.each { |train| game.buy_train(corporation, train, :free) }
    end
  end

  describe 'destination markers' do
    def marker_names(hex_id)
      game.hex_by_id(hex_id).tile.icons.map(&:name)
    end

    it 'marks each destination of each corporation on the map' do
      game.corporations.each do |corporation|
        game.destinations(corporation).each do |hex_id|
          expect(marker_names(hex_id)).to include("#{corporation.id}_destination")
        end
      end
    end

    it 'shows every destination of a shared hex' do
      expect(marker_names('M18')).to include('JJR_destination', 'JVR_destination')
    end

    it 'uses a destination icon that exists for every corporation with destinations' do
      game.corporations.reject { |corporation| game.destinations(corporation).empty? }.each do |corporation|
        expect(File).to exist("public/icons/#{game.destination_icon(corporation)}.svg")
      end
    end

    it 'moves the JJR marker on Jerusalem to the left corner, clear of the terrain cost' do
      locations = game.hex_by_id('M18').tile.icons.to_h { |icon| [icon.name, icon.loc] }

      expect(locations).to eq('JJR_destination' => '1.5', 'JVR_destination' => nil)
    end

    it 'keeps the markers when a tile is laid on the hex' do
      hex = game.hex_by_id('M18')
      hex.lay(game.tiles.find { |tile| tile.name == '57' })

      expect(marker_names('M18')).to include('JJR_destination', 'JVR_destination')
    end
  end

  describe 'destinations' do
    include_context 'ENR track from Abu Rudeis to Cairo'

    def card_rows
      game.status_array(corporation).map(&:first)
    end

    def reach_logs
      game.log.map(&:message).grep(/reaches its destination/)
    end

    it 'lists both destinations on the card, unchecked before they are reached' do
      expect(card_rows).to eq(['Destinations:', 'Cairo (D25)', 'Suez (G24)'])
    end

    it 'reaches destinations on routes linked to the home station, checking them on the card' do
      game.reach_destinations!(linked_routes)

      expect(game.reached_destinations(corporation)).to contain_exactly('D25', 'G24')
      expect(card_rows).to eq(['Destinations:', '✓ Cairo (D25)', '✓ Suez (G24)'])
      expect(reach_logs).to eq([
        'ENR reaches its destination Cairo (D25)',
        'ENR reaches its destination Suez (G24)',
      ])
    end

    it 'keeps the map markers of reached destinations' do
      game.reach_destinations!(linked_routes)

      expect(game.hex_by_id('D25').tile.icons.map(&:name)).to include('ENR_destination')
      expect(game.hex_by_id('G24').tile.icons.map(&:name)).to include('ENR_destination')
    end

    it 'reaches only the destinations the routes stop at' do
      game.reach_destinations!([real_route(trains[0], [], 'H25', 'G24', 'F23')])

      expect(card_rows).to eq(['Destinations:', 'Cairo (D25)', '✓ Suez (G24)'])
    end

    it 'does not reach a destination on a route that is not linked to the home station' do
      stop('D25').place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
      routes = []
      routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
      routes << real_route(trains[1], routes, 'E24', 'D25')

      game.reach_destinations!(routes)

      expect(game.reached_destinations(corporation)).to eq(['G24'])
    end

    it 'does not reach a town destination that an express train runs through without stopping' do
      express = game.depot.upcoming.find { |train| train.name == '4E' }
      game.buy_train(corporation, express, :free)

      game.reach_destinations!([real_route(express, [], 'H25', 'G24', 'F23')])

      expect(game.reached_destinations(corporation)).to be_empty
    end

    it 'reaches each destination once' do
      game.reach_destinations!([real_route(trains[0], [], 'H25', 'G24', 'F23')])
      game.reach_destinations!([real_route(trains[0], [], 'H25', 'G24', 'F23')])

      expect(reach_logs.size).to eq(1)
    end

    context 'when the second destination is reached' do
      before { corporation.share_price = game.stock_market.par_prices.find { |price| price.price == 100 } }

      it 'places the reserved shares in the Bank Pool and pays their market value to the corporation' do
        game.reserve_shares!(corporation)
        reserved = corporation.reserved_shares

        game.reach_destinations!([real_route(trains[0], [], 'H25', 'G24', 'F23')])

        expect(game.share_pool.shares_of(corporation)).to be_empty
        expect(corporation.cash).to eq(0)

        game.reach_destinations!(linked_routes)

        expect(game.share_pool.shares_of(corporation)).to match_array(reserved)
        expect(reserved.map(&:buyable).uniq).to eq([true])
        expect(corporation.reserved_shares).to be_empty
        expect(corporation.cash).to eq(200)
        expect(game.log.map(&:message).last).to eq(
          "ENR's 2 reserved shares are placed in the Bank Pool; ENR receives 200 L"
        )
      end

      it 'moves nothing while no shares are reserved' do
        game.reach_destinations!(linked_routes)

        expect(game.share_pool.shares_of(corporation)).to be_empty
        expect(corporation.cash).to eq(0)
      end
    end

    it 'is checked when routes are run' do
      routes = linked_routes
      round = double('round', 'routes=': nil, 'extra_revenue=': nil, routes: routes)
      step = Engine::Game::G1892CT::Step::Route.new(game, round)

      step.process_run_routes(Engine::Action::RunRoutes.new(corporation, routes: routes))

      expect(game.reached_destinations(corporation)).to contain_exactly('D25', 'G24')
    end
  end

  describe 'destination flow' do
    include_context 'ENR track from Abu Rudeis to Cairo'

    def process(action)
      game.process_action(action)
      raise game.exception if game.exception
    end

    def pass_turn_until
      pass_turn until yield
    end

    def at_route_step?
      game.round.active_step.is_a?(Engine::Game::G1892CT::Step::Route)
    end

    def run_routes(routes)
      process(Engine::Action::RunRoutes.new(corporation, routes: routes))
    end

    def withhold
      process(Engine::Action::Dividend.new(corporation, kind: 'withhold'))
    end

    def suez_route
      [real_route(trains[0], [], 'H25', 'G24', 'F23')]
    end

    def card_rows
      game.status_array(corporation).map(&:first)
    end

    before do
      pass_all
      game.players.each { |player| game.bank.spend(500, player) }
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      process(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 140))
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
      game.start_investor!(corporation, 2)
      pass_turn_until { at_route_step? }
    end

    it 'reaches the destinations over two operating rounds and then releases the reserved shares' do
      reserved = corporation.reserved_shares
      expect(reserved.size).to eq(2)
      expect(game.round.round_num).to eq(1)

      run_routes(suez_route)

      expect(game.reached_destinations(corporation)).to eq(['G24'])
      expect(card_rows).to eq(['Investor holds 2 shares (20%)', 'Destinations:', 'Cairo (D25)', '✓ Suez (G24)'])
      expect(corporation.reserved_shares).to match_array(reserved)
      expect(game.share_pool.shares_of(corporation)).to be_empty

      withhold
      pass_turn_until { at_route_step? }
      expect(game.round.round_num).to eq(2)
      cash = corporation.cash

      run_routes(linked_routes)

      expect(game.reached_destinations(corporation)).to eq(%w[G24 D25])
      expect(card_rows).to eq(['Investor holds 2 shares (20%)', 'Destinations:', '✓ Cairo (D25)', '✓ Suez (G24)'])
      expect(corporation.reserved_shares).to be_empty
      expect(game.share_pool.shares_of(corporation)).to match_array(reserved)
      expect(corporation.cash - cash).to eq(2 * corporation.share_price.price)
      expect(game.log.map(&:message).grep(/reaches its destination/).size).to eq(2)

      withhold
      pass_turn_until { game.round.is_a?(Engine::Game::G1892CT::Round::Stock) }
      buyer = game.current_entity
      share = game.share_pool.shares_of(corporation).first
      process(Engine::Action::BuyShares.new(buyer, shares: share, share_price: share.price))

      expect(share.owner).to eq(buyer)
    end

    it 'does not reach a destination when the routes are not linked to the home station' do
      stop('D25').place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
      routes = []
      routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
      routes << real_route(trains[1], routes, 'E24', 'D25')

      run_routes(routes)

      expect(game.reached_destinations(corporation)).to eq(['G24'])
      expect(corporation.reserved_shares.size).to eq(2)
    end
  end

  it 'names the unsold shares of every corporation the Treasury' do
    expect(game.ipo_name(game.corporation_by_id('ENR'))).to eq('Treasury')
    expect(game.ipo_name(game.bio)).to eq('Treasury')
  end

  describe 'reserved shares' do
    let(:corporation) { game.corporation_by_id('ENR') }

    before do
      pass_all
      game.players.each { |player| game.bank.spend(500, player) }
    end

    it 'reserves two treasury shares when a corporation starts' do
      start_in_stock_round(corporation)

      expect(corporation.reserved_shares.size).to eq(2)
      expect(corporation.reserved_shares.map(&:owner).uniq).to eq([corporation])
      expect(corporation.reserved_shares.map(&:president).uniq).to eq([false])
      expect(game.log.map(&:message)).to include('2 shares of ENR are reserved until both its destinations are reached')
    end

    it 'reserves no shares of corporations that have not started' do
      expect(game.corporations.flat_map(&:reserved_shares)).to be_empty
    end

    it 'keeps the reserved shares out of the Investor Private' do
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 140))
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
      game.start_investor!(corporation, 3)

      expect(game.investor_company(corporation).shares.map(&:buyable).uniq).to eq([true])
      expect(corporation.reserved_shares.map(&:owner).uniq).to eq([corporation])
    end

    it 'cannot be bought' do
      start_in_stock_round(corporation)

      buyable = corporation.shares_of(corporation).select(&:buyable)
      expect(buyable.size).to eq(corporation.shares_of(corporation).size - 2)
      expect(corporation.reserved_shares.map { |share| share.to_bundle.buyable }.uniq).to eq([false])
    end

    it 'counts as held by players for the sold out check' do
      start_in_stock_round(corporation)
      buyer = corporation.owner
      game.share_pool.transfer_shares(Engine::ShareBundle.new(corporation.shares_of(corporation).select(&:buyable)), buyer)

      expect(corporation.player_share_holders.values.sum).to eq(80)
      expect(game.sold_out?(corporation)).to be(true)
    end

    it 'is not sold out while unreserved shares remain in the treasury' do
      start_in_stock_round(corporation)

      expect(game.sold_out?(corporation)).to be(false)
    end

    it 'counts shares held by a bank-owned Investor Private for the sold out check' do
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 140))
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
      game.start_investor!(corporation, 2)
      buyer = corporation.owner
      game.share_pool.transfer_shares(Engine::ShareBundle.new(corporation.shares_of(corporation).select(&:buyable)), buyer)

      expect(game.investor_company(corporation).owner).to eq(game.bank)
      expect(game.investor_percent(corporation)).to eq(20)
      expect(game.sold_out?(corporation)).to be(true)
    end

    it 'is not sold out while a share is in the Bank Pool' do
      start_in_stock_round(corporation)
      buyer = corporation.owner
      treasury = corporation.shares_of(corporation).select(&:buyable)
      game.share_pool.transfer_shares(Engine::ShareBundle.new(treasury[0..-2]), buyer)
      game.share_pool.transfer_shares(treasury.last.to_bundle, game.share_pool)

      expect(game.sold_out?(corporation)).to be(false)
    end

    it 'names the reserved shares Reserved' do
      expect(game.ipo_reserved_name).to eq('Reserved')
    end
  end

  describe 'Oil Bonus' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:abu_rudeis) { game.hex_by_id('H25') }

    def stop(hex_id)
      tile = game.hex_by_id(hex_id).tile
      (tile.cities + tile.towns + tile.offboards).first
    end

    def route(*hex_ids)
      double('route', corporation: corporation, stops: hex_ids.map { |hex_id| stop(hex_id) }, routes: [])
    end

    def run(*routes)
      routes.each { |r| allow(r).to receive(:routes).and_return(routes) }
      routes.map { |r| game.oil_bonus(r) }
    end

    def place_token(hex_id)
      stop(hex_id).place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
    end

    it 'pays nothing before the Oil Fields token is placed' do
      expect(run(route('H25', 'D25'))).to eq([0])
    end

    context 'with the Oil Fields token on Abu Rudeis' do
      before { game.place_oil_fields_token!(abu_rudeis) }

      it 'adds 10 each for a listed city and a token, on the same stop' do
        expect(run(route('H25', 'D25'))).to eq([10])

        place_token('D25')

        expect(run(route('H25', 'D25'))).to eq([20])
      end

      it 'pays for each listed city, including Amman' do
        expect(run(route('H25', 'N17'))).to eq([10])
      end

      it 'lists the cities named in the SSSC description' do
        names = Engine::Game::G1892CT::Game::OIL_BONUS_HEXES.map { |id| game.hex_by_id(id).location_name }
        expect(game.company_by_id('SSSC').desc).to include("#{names[0..-2].join(', ')} and #{names.last}.")
      end

      it 'pays nothing for a destination that is not a listed city' do
        expect(run(route('H25', 'G24'))).to eq([0])
      end

      it 'pays nothing for routes that do not stop at Abu Rudeis' do
        expect(run(route('F23', 'D25'))).to eq([0])
      end

      it 'counts routes linked by a shared city, paying the set bonus on the first route' do
        expect(run(route('H25', 'F23'), route('F23', 'B21'))).to eq([20, 0])
      end

      it 'does not link routes that share only an offboard' do
        expect(run(route('H25', 'D31'), route('D31', 'B21'))).to eq([0, 0])
      end

      it 'leaves the stops of a disconnected route out of the set' do
        expect(run(route('H25', 'F23'), route('L15', 'M18'))).to eq([10, 0])
      end

      it 'counts each hex once for the whole set' do
        expect(run(route('H25', 'F23', 'D25'), route('F23', 'D25'))).to eq([20, 0])
      end
    end

    context 'with trains running on laid track' do
      include_context 'ENR track from Abu Rudeis to Cairo'

      before { game.place_oil_fields_token!(abu_rudeis) }

      it 'adds the bonus of the whole set to the revenue of the route that stops at Abu Rudeis' do
        abu_route, linked_route = linked_routes

        expect(abu_route.revenue).to eq(50 + 30)
        expect(linked_route.revenue).to eq(50)
      end

      it 'shows the bonus in the revenue string of that route only' do
        abu_route, linked_route = linked_routes

        expect(abu_route.revenue_str).to end_with('+ Oil 30 L')
        expect(linked_route.revenue_str).not_to include('Oil')
      end

      it 'counts only its own stops for a route without linked routes' do
        abu_route = real_route(trains[0], [], 'H25', 'G24', 'F23')

        expect(abu_route.revenue).to eq(50 + 20)
      end

      it 'leaves the stops of a disconnected route out of the bonus' do
        stop('D25').place_token(corporation, corporation.next_token, free: true, check_tokenable: false)
        routes = []
        routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
        routes << real_route(trains[1], routes, 'E24', 'D25')

        expect(routes.map(&:revenue)).to eq([50 + 20, 30])
      end

      def plus_train(name)
        game.depot.upcoming.find { |train| train.name == name }.tap { |train| game.buy_train(corporation, train, :free) }
      end

      it 'scores an n+m train route that stops at Abu Rudeis' do
        abu_route = real_route(plus_train('2+2'), [], 'H25', 'G24', 'F23')

        expect(abu_route.revenue).to eq(50 + 20)
        expect(abu_route.revenue_str).to end_with('+ Oil 20 L')
      end

      it 'pays the set bonus when n+m trains run linked routes' do
        routes = []
        routes << real_route(plus_train('2+2'), routes, 'H25', 'G24', 'F23')
        routes << real_route(plus_train('3+1'), routes, 'F23', 'E24', 'D25')

        expect(routes.map(&:revenue)).to eq([50 + 30, 50])
      end

      it 'pays the set bonus when the n+m train runs the linked route' do
        routes = []
        routes << real_route(trains[0], routes, 'H25', 'G24', 'F23')
        routes << real_route(plus_train('2D+2'), routes, 'F23', 'E24', 'D25')

        expect(routes.map(&:revenue)).to eq([50 + 30, (2 * 20) + 10 + (2 * 20)])
      end

      it 'includes the bonus when the auto-router scores route combinations' do
        router = Engine::AutoRouter.new(game)
        abu_route, linked_route = linked_routes

        expect(router.real_revenue([abu_route, linked_route])).to eq(130)
        expect(router.real_revenue([linked_route])).to eq(50)
      end
    end
  end

  describe 'bridge tiles' do
    def take_all_but_one(name)
      game.tiles.select { |tile| tile.name == name }.drop(1).each { |tile| game.tiles.delete(tile) }
      game.tiles.find { |tile| tile.name == name }
    end

    def close_company(sym)
      game.company_by_id(sym).close!
    end

    {
      '6' => %w[SSSC H25],
      '57' => %w[SSSC H25],
      '115' => %w[SSSC H25],
    }.each do |name, (sym, hex_id)|
      it "keeps the last ##{name} for #{sym} while #{sym} is open" do
        last = take_all_but_one(name)
        hex = game.hex_by_id(hex_id)

        expect(game.upgrades_to?(hex.tile, last)).to be(false)
        expect(game.upgrades_to?(hex.tile, last, selected_company: game.company_by_id(sym))).to be(true)
      end

      it "releases the last ##{name} once #{sym} closes" do
        last = take_all_but_one(name)
        close_company(sym)

        expect(game.upgrades_to?(game.hex_by_id(hex_id).tile, last)).to be(true)
      end
    end

    it 'does not hold back the last #4 or #58 while CdCS and DLEg are open' do
      town_hex = game.hex_by_id('K20')

      expect(%w[4 58].map { |name| game.upgrades_to?(town_hex.tile, take_all_but_one(name)) }).to all(be(true))
    end
  end

  describe 'private sales' do
    let(:seller) { game.players.last }
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:other_corporation) { game.corporation_by_id('DHR') }

    def give(sym, entity)
      company = game.company_by_id(sym)
      company.owner.companies.delete(company) if company.owner.respond_to?(:companies)
      company.owner = entity
      entity.companies << company
      company
    end

    def buy(buyer, company, price)
      game.process_action(Engine::Action::BuyCompany.new(buyer, company: company, price: price))
      raise game.exception if game.exception
    end

    it 'prices every private from 1 to its face value' do
      privates = game.companies.reject { |company| game.investor?(company) }

      expect(privates.map(&:min_price).uniq).to eq([1])
      expect(privates.map { |company| company.max_price - company.value }.uniq).to eq([0])
    end

    it 'values an Investor Private at the current market value of its shares' do
      pass_all
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 135))
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
      game.start_investor!(corporation, 2)
      investor = game.investor_company(corporation)
      expect(investor.value).to eq(134)

      game.stock_market.move_right(corporation)
      expect(investor.value).to eq(corporation.share_price.price * 2)
      expect([investor.min_price, investor.max_price]).to eq([1, investor.value])
    end

    it 'never offers a private held by a corporation to another corporation' do
      give('ATCo', corporation)
      give('CTCo', seller)

      expect(game.purchasable_companies(other_corporation).map(&:sym)).to eq(['CTCo'])
    end

    it 'lets a corporation buy from any player for 1 up to face value' do
      company = give('ATCo', seller)
      step = Engine::Step::BuyCompany.new(game, game.round)
      game.round.define_singleton_method(:just_sold_company=) { |_| nil }
      game.round.define_singleton_method(:company_sellers) { @company_sellers ||= {} }
      game.bank.spend(500, corporation)

      expect { step.buy_company(corporation, company, 0, seller) }.to raise_error(Engine::GameError, /between/)
      expect { step.buy_company(corporation, company, 51, seller) }.to raise_error(Engine::GameError, /between/)
      step.buy_company(corporation, company, 50, seller)
      expect(company.owner).to eq(corporation)
    end

    it 'ends the operating round after a corporation buys a private while others are still bank-owned' do
      pass_all
      company = place_company('PhSN')
      game.close_auctions!
      start_in_stock_round(corporation)
      pass_until_round(Engine::Round::Operating)
      owner = company.owner
      game.process_action(Engine::Action::BuyCompany.new(corporation, company: company, price: company.value))
      expect(game.companies.select { |c| c.owner == game.bank && c.revenue.positive? }).not_to be_empty

      cash = corporation.cash
      pass_turn while game.round.round_num == 1 && !game.exception
      raise game.exception if game.exception

      expect(game.round).to be_a(Engine::Round::Operating)
      expect(game.round.round_num).to eq(2)
      expect(company.owner).to eq(corporation)
      expect(owner.companies).not_to include(company)
      expect(corporation.cash).to eq(cash + company.revenue)
    end

    describe 'between players in the stock round' do
      before { pass_all }

      let(:buyer) { game.current_entity }

      it 'offers no privates of other players' do
        give('ATCo', seller)
        step = game.round.active_step

        expect(step.actions(buyer)).not_to include('buy_company')
        expect(step.purchasable_companies(buyer)).to be_empty
      end

      it 'rejects buying a private from another player' do
        company = give('ATCo', seller)

        expect { buy(buyer, company, company.value) }.to raise_error(Engine::GameError)
        expect(company.owner).to eq(seller)
      end
    end
  end

  describe 'trains between corporations' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:seller) { game.corporation_by_id('DHR') }
    let(:seller_president) { (game.players - [corporation.owner]).first }

    def step
      game.round.active_step
    end

    def reach_buy_train
      pass_all
      advance_to_phase('B')
      game.players.each { |p| game.bank.spend(500, p) }
      start_in_stock_round(corporation)
      pass_turn until step.is_a?(Engine::Game::G1892CT::Step::BuyTrain)
    end

    def start_seller
      game.par_corporation(seller, game.stock_market.par_prices.find { |price| price.price == 67 })
      seller.ipoed = true
      game.share_pool.transfer_shares(seller.presidents_share.to_bundle, seller_president)
    end

    def seller_train
      start_seller
      train = game.depot.depot_trains.find { |t| t.name == '2T' }
      game.buy_train(seller, train, :free)
      train
    end

    def seller_permanent_train
      start_seller
      company = game.company_by_id('2PT')
      company.owner.companies.delete(company) if company.owner.respond_to?(:companies)
      company.owner = seller
      seller.companies << company
      game.convert_permanent_train!
      game.permanent_train
    end

    def buy_action(train, price)
      Engine::Action::BuyTrain.new(corporation, train: train, price: price)
    end

    before { reach_buy_train }

    it 'buys from a corporation with a different president' do
      train = seller_train
      expect(seller.owner).not_to eq(corporation.owner)
      expect(step.buyable_trains(corporation)).to include(train)

      step.process_buy_train(buy_action(train, 1))
      expect(train.owner).to eq(corporation)
    end

    it 'accepts any price from 1 up to the cash of the buying corporation' do
      train = seller_train
      cash = corporation.cash
      expect(step.spend_minmax(corporation, train)).to eq([1, cash])

      [0, cash + 1].each do |price|
        expect { step.process_buy_train(buy_action(train, price)) }.to raise_error(Engine::GameError)
      end

      step.process_buy_train(buy_action(train, cash))
      expect(train.owner).to eq(corporation)
      expect(corporation.cash).to eq(0)
    end

    it 'never offers the 2P train' do
      train = seller_permanent_train
      expect(train.owner).to eq(seller)

      expect(step.buyable_trains(corporation)).not_to include(train)
      expect { step.process_buy_train(buy_action(train, 1)) }.to raise_error(Engine::GameError)
    end

    it 'caps a forced purchase from another corporation at face value' do
      train = seller_train
      allow(game).to receive(:must_buy_train?).and_return(true)
      corporation.spend(corporation.cash - 10, game.bank)
      expect(corporation.owner.cash).to be > train.price
      expect(step.spend_minmax(corporation, train)).to eq([1, train.price])

      expect { step.process_buy_train(buy_action(train, train.price + 1)) }.to raise_error(Engine::GameError)
      step.process_buy_train(buy_action(train, train.price))
      expect(train.owner).to eq(corporation)
    end
  end

  describe '4E express trains' do
    let(:express) { game.depot.trains.find { |train| train.name == '4E' } }
    let(:city) { game.hex_by_id('B21').tile.cities.first }
    let(:offboard) { game.hex_by_id('A22').tile.offboards.first }
    let(:other_offboard) { game.hex_by_id('B19').tile.offboards.first }
    let(:town) { Engine::Tile.for('3').towns.first }

    def route_through(stops, train = express)
      double(train: train, phase: game.phase, visited_stops: stops)
    end

    it 'skips towns' do
      stops = [city, town, offboard]

      expect { game.check_distance(route_through(stops), stops, express) }.not_to raise_error
    end

    it 'counts at most 4 cities or offboards' do
      stops = [city, offboard, other_offboard, game.hex_by_id('D31').tile.offboards.first,
               game.hex_by_id('P3').tile.offboards.first]

      expect { game.check_distance(route_through(stops), stops, express) }.to raise_error(Engine::GameError)
    end

    it 'must start and end in a city or offboard' do
      [[city, town], [town, city, offboard]].each do |stops|
        expect { game.check_distance(route_through(stops), stops, express) }
          .to raise_error(Engine::GameError, /must start and end in a city or offboard/)
      end
    end

    it 'does not restrict the ends of other trains' do
      train = game.depot.trains.find { |t| t.name == '3T' }
      stops = [city, town]

      expect { game.check_distance(route_through(stops, train), stops, train) }.not_to raise_error
    end

    it 'doubles the first and last stops' do
      stops = [city, town, offboard]
      ends = city.route_revenue(game.phase, express) + offboard.route_revenue(game.phase, express)

      expect(ends).to be_positive
      expect(game.express_end_revenue(route_through(stops))).to eq(ends)
    end

    it 'does not double stops for other trains' do
      train = game.depot.trains.find { |t| t.name == '5T' }

      expect(game.express_end_revenue(route_through([city, offboard], train))).to eq(0)
    end
  end

  describe 'n+m and nD+m trains' do
    let(:cities) do
      [game.hex_by_id('B21').tile.cities.first] +
        %w[A22 B19 D31 P3].map { |id| game.hex_by_id(id).tile.offboards.first }
    end
    let(:towns) { Array.new(4) { Engine::Tile.for('3').towns.first } }

    def train(name)
      game.depot.trains.find { |t| t.name == name }
    end

    def check(name, stops)
      game.check_distance(double(train: train(name)), stops, train(name))
    end

    it 'allows at most n cities or offboards' do
      { '2+2' => 2, '2+2W' => 2, '3+1' => 3, '2D+2' => 2, '3D+3' => 3 }.each do |name, majors|
        expect { check(name, cities.take(majors)) }.not_to raise_error
        expect { check(name, cities.take(majors + 1)) }.to raise_error(Engine::GameError), name
      end
    end

    it 'fills the remaining stops with towns, which may also use the city slots' do
      expect { check('2+2', cities.take(2) + towns.take(2)) }.not_to raise_error
      expect { check('2+2', cities.take(1) + towns.take(3)) }.not_to raise_error
      expect { check('3+1', cities.take(3) + towns.take(1)) }.not_to raise_error
      expect { check('2+2', cities.take(2) + towns.take(3)) }.to raise_error(Engine::GameError)
    end

    it 'doubles cities and offboards on nD+m trains, but not towns' do
      %w[2D+2 3D+3].each do |name|
        expect(cities.map { |stop| stop.revenue_multiplier(train(name)) }.uniq).to eq([2])
        expect(towns.first.revenue_multiplier(train(name))).to eq(1)
      end
      expect(cities.first.revenue_multiplier(train('2+2'))).to eq(1)
    end
  end

  describe 'home station' do
    let(:corporation) { game.corporation_by_id('ENR') }
    let(:home) { game.hex_by_id('B21').tile.cities.first }
    let(:elsewhere) { game.hex_by_id('A22').tile.offboards.first }

    def route_through(stops)
      double(corporation: corporation, visited_stops: stops)
    end

    before { home.place_token(corporation, corporation.tokens.first, free: true) }

    it 'requires at least one train to run to or through the home station' do
      expect { game.check_home_station([route_through([elsewhere, home]), route_through([elsewhere])]) }
        .not_to raise_error
      expect { game.check_home_station([route_through([elsewhere])]) }
        .to raise_error(Engine::GameError, /home station/)
    end

    it 'accepts a 2P train route as the one running to or through the home station' do
      two_p = route_through([elsewhere, home])
      allow(two_p).to receive(:train).and_return(game.permanent_train)

      expect { game.check_home_station([two_p, route_through([elsewhere])]) }.not_to raise_error
      expect { game.check_home_station([two_p]) }.not_to raise_error
    end

    it 'accepts having no routes' do
      expect { game.check_home_station([]) }.not_to raise_error
    end

    it 'does not flag individual routes while they are being drafted' do
      expect { game.check_route_combination([route_through([elsewhere])]) }.not_to raise_error
    end

    it 'does not flag the combined routes while they are being drafted' do
      route = route_through([elsewhere])
      allow(route).to receive(:revenue).and_return(20)

      expect(game.routes_revenue([route])).to eq(20)
    end

    it 'makes the auto-router skip route combinations that miss the home station' do
      router = Engine::AutoRouter.new(game)
      routes = [route_through([elsewhere]), route_through([elsewhere, home])].map do |route|
        allow(route).to receive_messages(clear_cache!: nil, 'routes=': nil, revenue: 20)
        route
      end

      expect(router.real_revenue(routes.take(1))).to eq(-1)
      expect(router.real_revenue(routes)).to eq(40)
    end

    it 'rejects submitted routes that miss the home station' do
      step = Engine::Game::G1892CT::Step::Route.new(game, game.round)
      action = double(routes: [route_through([elsewhere])])

      expect { step.process_run_routes(action) }.to raise_error(Engine::GameError, /home station/)
    end
  end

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

    it 'uses the 1892CT dividend step in operating rounds' do
      round = game.operating_round(1)

      expect(round.steps.map(&:class)).to include(Engine::Game::G1892CT::Step::Dividend)
      expect(round.steps.map(&:class)).not_to include(Engine::Step::Dividend)
    end

    it 'floats railway corporations at 20% with incremental capitalization' do
      railways = game.corporations.reject { |c| c == game.bio }
      expect(railways.map(&:float_percent).uniq).to eq([20])
      expect(railways.map(&:capitalization).uniq).to eq([:incremental])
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

    it 'requires selling before buying' do
      expect(described_class::SELL_BUY_ORDER).to eq(:sell_buy)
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
      expect(game.log.map(&:message).grep(/from #{Regexp.escape(investor.name)}/)).to be_empty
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

    it 'uses the 1892CT buy/sell/par step in stock rounds' do
      expect(step).to be_a(Engine::Game::G1892CT::Step::BuySellParShares)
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

      expect(game.log.map(&:message)).to include("#{corporation.name} is sold out and moves up 2 times")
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

    it 'gives no corporation a separate IPO price' do
      expect(game.corporations.map(&:always_market_price).uniq).to eq([true])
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
        expect(game.log.map(&:message).last).to include(game.format_currency(cmv))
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

  describe 'bank of money' do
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

      expect(game.round.g1892ct_view).to eq(:stock_round)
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
      expect(game.log.map(&:message).last(2))
        .to eq(["#{player.name} sells 70% of BIO to the Treasury and receives #{game.format_currency(proceeds)}",
                "BIO's share price moves down from #{game.format_currency(share_price.price)} to "\
                "#{game.format_currency(bio.share_price.price)}"])
    end

    it 'moves right once or twice on revenue, and left on revenue below half its CMV' do
      game.move_bio!(180)
      expect(bio.share_price.price).to eq(109)

      game.move_bio!(109)
      expect(bio.share_price.price).to eq(115)

      game.move_bio!(58)
      expect(bio.share_price.price).to eq(115)

      game.move_bio!(57)
      expect(bio.share_price.price).to eq(109)
      expect(bio.par_price.price).to eq(109)
    end

    it 'moves around the market like a regular corporation' do
      game.move_bio!(0)
      expect(bio.share_price.coordinates).to eq([1, 0])

      game.stock_market.move(bio, [1, 13])
      game.move_bio!(10_000)
      expect(bio.share_price.coordinates).to eq([0, 13])

      game.move_bio!(10_000)
      expect(bio.share_price.coordinates).to eq([0, 13])
    end

    it 'moves along a row in the middle of the market' do
      game.stock_market.move(bio, [3, 5])
      game.move_bio!(100)
      expect(bio.share_price.coordinates).to eq([3, 6])
      expect(bio.par_price.price).to eq(108)

      game.stock_market.move(bio, [3, 5])
      game.move_bio!(200)
      expect(bio.share_price.coordinates).to eq([3, 7])

      game.stock_market.move(bio, [3, 5])
      game.move_bio!(50)
      expect(bio.share_price.coordinates).to eq([3, 5])

      game.move_bio!(49)
      expect(bio.share_price.coordinates).to eq([3, 4])
      expect(game.log.last.message).to eq("BIO's share price moves left from 100 L to 93 L")
    end

    it 'moves down from the left edge of a row in the middle of the market' do
      game.stock_market.move(bio, [5, 0])
      game.move_bio!(0)

      expect(bio.share_price.coordinates).to eq([6, 0])
    end

    it 'moves left along the bottom row and stays in its bottom-left corner' do
      game.stock_market.move(bio, [10, 2])
      game.move_bio!(0)
      expect(bio.share_price.coordinates).to eq([10, 1])

      game.move_bio!(0)
      expect(bio.share_price.coordinates).to eq([10, 0])

      game.move_bio!(0)
      expect(bio.share_price.coordinates).to eq([10, 0])
    end

    it 'moves up from the right end of the bottom row' do
      game.stock_market.move(bio, [10, 4])
      game.move_bio!(50)
      expect(bio.share_price.coordinates).to eq([9, 4])

      game.stock_market.move(bio, [10, 3])
      game.move_bio!(80)
      expect(bio.share_price.coordinates).to eq([9, 4])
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
      expect(game.log.map(&:message)).to include('BIO is sold out and moves up 2 times')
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

    it 'does not end the game at the right edge of the market' do
      20.times { game.move_bio!(10_000) }

      expect(game.stock_market.max_reached?).to be_falsy
      expect(game.class::GAME_END_CHECK).not_to have_key(:stock_market)
      expect(game.stock_market.market.flatten.compact.select(&:end_game_trigger?)).to be_empty
    end

    it 'uses its own card view' do
      expect(game.corporation_view(bio)).to eq('G1892CT::BanqueImperialeOttomane')
      expect(game.corporation_view(game.corporation_by_id('ENR'))).to be_nil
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

    it 'allows two builds, only one of which may be an upgrade' do
      expect(game.tile_lays(corporation)).to eq([{ lay: true, upgrade: true }, { lay: true, upgrade: :not_if_upgraded }])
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

      it 'rejects bankruptcy while a loan is available' do
        give_away_shares

        expect(game.can_go_bankrupt?(president, corporation)).to be(false)
        game.process_action(Engine::Action::Bankrupt.new(corporation))
        expect(game.exception).to be_a(Engine::GameError)
      end

      it 'allows bankruptcy only without sellable shares or loans, and eliminates the president' do
        give_away_shares
        max_out_loans

        expect(game.can_go_bankrupt?(president, corporation)).to be(true)
        game.process_action(Engine::Action::Bankrupt.new(corporation))
        raise game.exception if game.exception

        expect(president.bankrupt).to be(true)
        expect(corporation.closed?).to be(true)
        expect(game.finished).to be(false)
      end
    end
  end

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
      expect(game.log.map(&:message).grep(/ wins /).size).to eq(4)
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
          expect(game.log.map(&:message))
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

        expect(game.round.g1892ct_view).to eq(:auction_round)
      end

      it 'lets the winner of a President share par at no more than half the winning bid' do
        player = game.current_entity
        bid(enr, 170)
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        pass_bidding

        expect(step).to be_a(Engine::Game::G1892CT::Step::AuctionPar)
        expect(step.current_entity).to eq(player)
        expect(step.get_par_prices(player, enr).map(&:price)).to match_array([80, 67])
      end

      it 'offers auction par prices without a cash-based share count' do
        bid(enr, 170)
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        pass_bidding

        expect(step.par_price_only(enr, step.get_par_prices(step.current_entity, enr).first)).to be(true)
      end

      it 'makes the winner the acting player while choosing par and Investor Private size' do
        player = game.current_entity
        bid(enr, 170)
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        pass_bidding

        expect(game.round.current_entity).to eq(player)
        expect(step.committed_cash(player)).to eq(170)

        par = game.stock_market.par_prices.find { |price| price.price == 80 }
        game.process_action(Engine::Action::Par.new(player, corporation: enr, share_price: par))

        expect(step).to be_a(Engine::Game::G1892CT::Step::InvestorSize)
        expect(game.round.current_entity).to eq(player)
      end

      it 'rejects a par above half the winning bid' do
        bid(enr, 170)
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        pass_bidding
        too_high = game.stock_market.par_prices.find { |price| price.price == 95 }
        game.process_action(Engine::Action::Par.new(step.current_entity, corporation: enr, share_price: too_high))

        expect(game.exception).to be_a(Engine::GameError)
      end

      def win_and_par(price: 170, par: 80)
        player = game.current_entity
        bid(enr, price)
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        pass_bidding
        share_price = game.stock_market.par_prices.find { |p| p.price == par }
        game.process_action(Engine::Action::Par.new(player, corporation: enr, share_price: share_price))
        player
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

      it 'asks the President for the Investor Private size after par' do
        player = win_and_par

        expect(step).to be_a(Engine::Game::G1892CT::Step::InvestorSize)
        expect(step.current_entity).to eq(player)
        expect(step.choices).to eq('0' => 'No Investor', '1' => '1 Share', '2' => '2 Shares', '3' => '3 Shares')
      end

      it 'starts the corporation without an Investor Private in the Black phase' do
        advance_to_phase('F')
        win_and_par

        expect(game.exception).to be_nil
        expect(game.pending_investor_corporation).to be_nil
        expect(step).not_to be_a(Engine::Game::G1892CT::Step::InvestorSize)
        expect(investor.owner).to be_nil
        expect(enr.percent_of(enr)).to eq(80)
        expect(game.log.map(&:message)).to include('WWI: ENR starts without an Investor Private')
      end

      it 'asks for the Investor Private size again in the Grey phase' do
        advance_to_phase('G')
        win_and_par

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

        expect(game.log.map(&:message).count('ENR floats')).to eq(1)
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
        expect(game.log.map(&:message)).to include("#{player.name} wins #{investor.name} for #{game.format_currency(160)}")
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

  describe 'bank round' do
    let(:bio) { game.bio }

    def player(name)
      game.players.find { |p| p.name == name }
    end

    def choose(choice)
      game.process_action(Engine::Action::Choose.new(game.current_entity, choice: choice.to_s))
    end

    def take_loans_in_first_loan_round(counts)
      pass_all
      place_company('ATCo')
      pass_until_round(Engine::Game::G1892CT::Round::Loan)
      until game.round.is_a?(Engine::Game::G1892CT::Round::Stock)
        count = counts.delete(game.current_entity.name)
        count ? choose(count) : pass_turn
      end
    end

    def give_bio_share(holder)
      share = bio.shares_of(bio).reject(&:president).first
      game.share_pool.transfer_shares(Engine::ShareBundle.new(share), holder)
    end

    def set_cash(holder, amount)
      holder.spend(holder.cash - amount, game.bank) if holder.cash > amount
      game.bank.spend(amount - holder.cash, holder) if holder.cash < amount
    end

    def bank_round_messages
      messages = game.log.map(&:message)
      start = messages.rindex { |message| message.start_with?('-- Bank Round') }
      messages[start..]
    end

    it 'collects interest in priority order and pays half of it, rounded down to 10, as a dividend' do
      take_loans_in_first_loan_round('b' => 3, 'c' => 1)
      give_bio_share(player('a'))
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      debtors = game.players.reject { |p| p.loans.empty? }.map(&:name)
      owes = bank_round_messages.select { |message| message.include?(' owes ') }
      expect(owes.map { |message| message.split.first }).to eq(debtors)
      expect(bank_round_messages).to include('b owes 30 L interest (3 loans at 5%+5%)',
                                             'b pays 30 L interest to the BIO',
                                             'c owes 5 L interest (1 loan at 5%+0%)',
                                             'c pays 5 L interest to the BIO',
                                             'BIO collected 35 L interest and pays a dividend of 10 L (1 L per share)',
                                             'a receives 1 L',
                                             'BIO returns 34 L to The Bank')
      expect(bio.cash).to eq(0)
      expect(bio.share_price.price).to eq(82)
      expect(game.round.active_step).to be_a(Engine::Game::G1892CT::Step::RepayLoans)
    end

    describe 'WWI' do
      it 'is declared when the Black phase starts and moves the BIO CMV one step left immediately' do
        expect(game.wwi?).to be(false)
        expect(game.banque_imperiale_ottomane_notice).to be_nil
        advance_to_phase('F')

        expect(game.wwi?).to be(true)
        expect(game.banque_imperiale_ottomane_notice).to eq('WWI')
        expect(bio.share_price.price).to eq(82)
        expect(game.log.map(&:message)).to include('-- WWI: the BIO CMV moves one step left, and interest in the next '\
                                                   'Bank Round is charged at Prime one step up --',
                                                   "BIO's share price moves down from 90 L to 82 L")
      end

      def auction_atco_then_pass_until_round(klass)
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        yield
        pass_until_round(klass)
      end

      it 'skips a Loan Round that starts in the Black phase' do
        auction_atco_then_pass_until_round(Engine::Round::Stock) { advance_to_phase('F') }

        messages = game.log.map(&:message)
        auctioned = messages.rindex('Items were auctioned in the Auction Round => Loan Round')
        expect(messages[auctioned + 1]).to eq('WWI: no Loan Round during the Black phase')
        expect(messages[auctioned + 2]).to eq('-- Stock Round 1.2 --')
        expect(messages.count { |message| message.start_with?('-- Loan Round') }).to eq(1)
      end

      it 'runs the Loan Round again in the Grey phase' do
        auction_atco_then_pass_until_round(Engine::Game::G1892CT::Round::Loan) { advance_to_phase('G') }

        expect(game.log.map(&:message)).not_to include('WWI: no Loan Round during the Black phase')
      end

      it 'opens the black 100 Corp Start space in the Black and Grey phases' do
        wwi_space = game.stock_market.market[3][5]
        expect([wwi_space.price, wwi_space.type]).to eq([100, :par_1])
        expect(game.available_par_prices.map(&:price)).to eq([95, 80, 67])

        advance_to_phase('F')
        expect(game.available_par_prices.map(&:price)).to eq([100, 95, 80, 67])

        advance_to_phase('I')
        expect(game.available_par_prices).to include(wwi_space)
      end

      it 'offers the WWI Corp Start space in auction par only when the bid covers it' do
        corporation = game.corporation_by_id('ENR')
        advance_to_phase('F')

        expect(game.auction_par_prices(corporation, 200).map(&:price)).to eq([100, 95, 80, 67])
        expect(game.auction_par_prices(corporation, 199).map(&:price)).to eq([95, 80, 67])
      end

      it 'colors the par spaces yellow, the WWI Corp Start space black and the multiple buy spaces gray' do
        expect(described_class::STOCKMARKET_COLORS.values_at(:par, :par_1, :multiple_buy)).to eq(%i[yellow black gray])
        expect(described_class::MARKET_TEXT[:par_1]).to eq('WWI Corp Start (Black and Grey phases)')
      end

      it 'does not count certs of corporations in the multiple buy spaces towards the cert limit' do
        share_price = game.stock_market.market.flatten.compact.find { |sp| sp.type == :multiple_buy }
        corporation = game.corporations.first
        corporation.share_price = share_price

        expect(corporation.counts_for_limit).to be(false)
        expect(described_class::MARKET_TEXT[:multiple_buy])
          .to eq('Certs not counted towards cert limit; President can buy 2 shares; move up 2 on sell out')
      end

      it 'is not declared again by later phases' do
        advance_to_phase('F')
        game.end_wwi!
        advance_to_phase('G')

        expect(game.wwi?).to be(false)
        expect(bio.share_price.price).to eq(82)
      end

      it 'charges interest at Prime one step up in the next Bank Round only' do
        take_loans_in_first_loan_round('b' => 3, 'c' => 1)
        advance_to_phase('F')
        expect(game.player_card_rows(player('b'))).to eq(['OT Loans 3/5', '15% 45 L'])
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(bank_round_messages).to include('WWI: interest is charged at 10% instead of the 5% Prime',
                                               'b owes 45 L interest (3 loans at 10%+5%)',
                                               'c owes 10 L interest (1 loan at 10%+0%)')
        expect(bank_round_messages).not_to include("BIO's share price moves down from 90 L to 82 L")
        expect(game.wwi_status).to eq('WWI: interest is charged at 10% (Prime one step up from 5%).')

        pass_until_round(Engine::Game::G1892CT::Round::Stock)

        expect(game.wwi?).to be(false)
        expect(game.log.map(&:message)).to include('WWI: war is over, interest rate reverted to the 5% Prime')
        expect(game.wwi_status).to be_nil
        expect(game.banque_imperiale_ottomane_notice).to be_nil
        expect(game.player_interest_rate(player('b'))).to eq(10)
      end
    end

    it 'moves the BIO CMV by the interest collected, not the dividend' do
      game.bank.spend(90, bio)
      game.pay_bio_dividend!
      expect(bio.share_price.price).to eq(99)

      game.bank.spend(198, bio)
      game.pay_bio_dividend!
      expect(bio.share_price.price).to eq(115)

      game.bank.spend(57, bio)
      game.pay_bio_dividend!
      expect(bio.share_price.price).to eq(109)

      game.bank.spend(55, bio)
      game.pay_bio_dividend!
      expect(bio.share_price.price).to eq(109)
    end

    it 'records the last BIO dividend' do
      expect(game.bio_last_dividend).to be_nil
      game.bank.spend(90, bio)
      game.pay_bio_dividend!
      expect(game.bio_last_dividend).to eq(40)
    end

    it 'moves the BIO CMV down at the left edge and up at the right end of a row' do
      game.pay_bio_dividend!
      expect(bio.share_price.coordinates).to eq([1, 0])
      expect(game.log.last.message).to eq("BIO's share price moves down from 90 L to 82 L")

      game.stock_market.move(bio, [2, 12])
      game.bank.spend(400, bio)
      game.pay_bio_dividend!
      expect(bio.share_price.coordinates).to eq([1, 12])
    end

    describe 'short-term loans' do
      def act_in_first_loan_round(acts)
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)
        until game.round.is_a?(Engine::Game::G1892CT::Round::Stock)
          queue = acts[game.current_entity.name]
          act = queue.is_a?(Array) ? queue.shift : acts.delete(game.current_entity.name)
          if act.is_a?(Hash)
            game.process_action(Engine::Action::Choose.new(game.current_entity, choice: act))
          elsif act
            choose(act)
          else
            pass_turn
          end
        end
      end

      it 'counts Open-Term and Short-Term Loans taken, and projects the short-term interest' do
        act_in_first_loan_round('b' => 3, 'c' => { 'slot' => 0, 'price' => 120 })

        expect(game.bio_loans_taken).to eq(3)
        expect(game.short_term_loans_taken).to eq(1)
        expect(game.bio_projected_interest).to eq(30 + 20)
      end

      it 'collects Open-Term interest first, then the short-term return: principal to the Bank, interest to the BIO' do
        act_in_first_loan_round('b' => 3, 'c' => { 'slot' => 0, 'price' => 120 })
        cash = player('c').cash
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        owes = bank_round_messages.select { |message| message.include?(' owes ') }
        expect(owes).to eq(['b owes 30 L interest (3 loans at 5%+5%)',
                            'c owes 120 L for Short-Term Loans (1 Short-Term Loan: 100 L + 20 L interest)'])
        expect(bank_round_messages).to include(
          'c repays 100 L to The Bank and pays 20 L interest to the BIO for Short-Term Loans',
          a_string_starting_with('BIO collected 50 L interest'),
        )
        expect(player('c').cash).to eq(cash - 120)
        expect([player('c').short_term_loans, player('c').short_term_return]).to eq([0, 0])
        expect(game.short_term_loans_taken).to eq(0)
        expect(game.round.active_step).to be_a(Engine::Game::G1892CT::Step::RepayLoans)
      end

      it 'turns a short-term return the player cannot pay into Open-Term Loans' do
        act_in_first_loan_round('c' => { 'slot' => 0, 'price' => 120 })
        set_cash(player('c'), 5)
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(game.current_entity).to eq(player('c'))
        expect(bank_round_messages).to include('c must raise 115 L by selling shares or taking loans')

        choose('loan')
        expect(game.current_entity).to eq(player('c'))
        choose('loan')

        expect(player('c').loans.size).to eq(2)
        expect(player('c').cash).to eq(85)
        expect(player('c').short_term_return).to eq(0)
        expect(game.round.active_step).to be_a(Engine::Game::G1892CT::Step::RepayLoans)
      end

      it 'lets a player raise the short-term return by selling shares' do
        act_in_first_loan_round('c' => { 'slot' => 0, 'price' => 120 })
        give_bio_share(player('c'))
        set_cash(player('c'), 40)
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(game.current_entity).to eq(player('c'))
        expect(game.round.actions_for(player('c'))).to include('sell_shares', 'choose')
        bundle = game.bundles_for_corporation(player('c'), bio).first
        game.process_action(Engine::Action::SellShares.new(player('c'), shares: bundle.shares,
                                                                        share_price: bundle.price_per_share,
                                                                        percent: bundle.percent))

        expect(game.exception).to be_nil
        expect(player('c').loans).to be_empty
        expect(player('c').cash).to eq(10)
        expect(player('c').short_term_return).to eq(0)
        expect(bank_round_messages).to include('c must raise 80 L by selling shares or taking loans',
                                               'c repays 100 L to The Bank and pays 20 L interest to the BIO '\
                                               'for Short-Term Loans')
      end

      it 'runs a separate emergency for the interest and for the short-term return of a player holding both' do
        act_in_first_loan_round('c' => [1, { 'slot' => 0, 'price' => 120 }])
        expect([player('c').loans.size, player('c').short_term_return]).to eq([1, 120])
        set_cash(player('c'), 0)
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(game.current_entity).to eq(player('c'))
        expect(bank_round_messages).to include('c owes 5 L interest (1 loan at 5%+0%)',
                                               'c must raise 5 L by selling shares or taking loans')
        choose('loan')

        expect(bank_round_messages).to include('c pays 5 L interest to the BIO',
                                               'c must raise 25 L by selling shares or taking loans')
        expect(game.current_entity).to eq(player('c'))
        choose('loan')

        expect(game.exception).to be_nil
        expect(player('c').loans.size).to eq(3)
        expect(player('c').cash).to eq(75)
        expect(player('c').short_term_return).to eq(0)
        expect(game.round.active_step).to be_a(Engine::Game::G1892CT::Step::RepayLoans)
      end

      it 'bankrupts a player on the short-term return after an emergency that covered the interest' do
        act_in_first_loan_round('c' => [1, { 'slot' => 0, 'price' => 120 }])
        give_bio_share(player('c'))
        set_cash(player('c'), 0)
        allow(game).to receive(:can_take_emergency_loan?).and_return(false)
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        bundle = game.bundles_for_corporation(player('c'), bio).first
        game.process_action(Engine::Action::SellShares.new(player('c'), shares: bundle.shares,
                                                                        share_price: bundle.price_per_share,
                                                                        percent: bundle.percent))

        expect(game.exception).to be_nil
        expect(bank_round_messages).to include('c pays 5 L interest to the BIO',
                                               'c must raise 35 L by selling shares or taking loans')
        expect(game.current_entity).to eq(player('c'))
        expect(game.round.active_step.actions(player('c'))).to eq(%w[bankrupt])

        game.process_action(Engine::Action::Bankrupt.new(player('c')))

        expect(game.exception).to be_nil
        expect(player('c').bankrupt).to be(true)
        expect(bank_round_messages).to include('-- c is bankrupt and is eliminated from the game --',
                                               'c pays 20 L of 20 L Short-Term interest to the BIO',
                                               'c pays 65 L of 100 L Short-Term principal to The Bank')
        expect(bank_round_messages).not_to include(a_string_including('angry'))
        expect(player('c').short_term_return).to eq(0)
        expect(game.finished).to be(false)
      end

      it 'skips the short-term return of a player who went bankrupt on interest' do
        act_in_first_loan_round('c' => [1, { 'slot' => 0, 'price' => 120 }])
        set_cash(player('c'), 0)
        allow(game).to receive(:can_take_emergency_loan?).and_return(false)
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        game.process_action(Engine::Action::Bankrupt.new(player('c')))

        expect(game.exception).to be_nil
        expect(player('c').bankrupt).to be(true)
        expect(bank_round_messages).to include('c pays 0 L of 5 L Open-Term interest to the BIO',
                                               'c pays 0 L of 20 L Short-Term interest to the BIO',
                                               'The angry BIO removes 2 loans from the pool')
        expect(bank_round_messages).not_to include(a_string_including('for Short-Term Loans ('))
        expect(game.finished).to be(false)
      end

      it 'bankrupts a player who cannot raise the short-term return' do
        act_in_first_loan_round('c' => { 'slot' => 0, 'price' => 120 })
        set_cash(player('c'), 5)
        allow(game).to receive(:can_take_emergency_loan?).and_return(false)
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(game.round.active_step.actions(player('c'))).to eq(%w[bankrupt])
        game.process_action(Engine::Action::Bankrupt.new(player('c')))

        expect(game.exception).to be_nil
        expect(player('c').bankrupt).to be(true)
        expect(bank_round_messages).to include('c pays 5 L of 20 L Short-Term interest to the BIO',
                                               'The angry BIO removes 1 loan from the pool')
        expect(game.finished).to be(false)
      end
    end

    it 'lets a player who cannot pay raise money by selling shares or taking a loan' do
      take_loans_in_first_loan_round('b' => 3)
      give_bio_share(player('b'))
      set_cash(player('b'), 5)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      step = game.round.active_step
      expect(step).to be_a(Engine::Game::G1892CT::Step::CollectInterest)
      expect(game.current_entity).to eq(player('b'))
      expect(game.round.actions_for(player('b'))).to include('sell_shares', 'choose')
      expect(bank_round_messages).to include('b must raise 25 L by selling shares or taking loans')

      choose('loan')

      expect(player('b').loans.size).to eq(4)
      expect(player('b').cash).to eq(76)
      expect(bank_round_messages).to include('b takes 1 loan from the BIO and receives 100 L',
                                             'b pays 30 L interest to the BIO')
      expect(game.round.active_step).to be_a(Engine::Game::G1892CT::Step::RepayLoans)
    end

    it 'stops the emergency once a share sale covers the interest' do
      take_loans_in_first_loan_round('b' => 3)
      give_bio_share(player('b'))
      set_cash(player('b'), 5)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      bundle = game.bundles_for_corporation(player('b'), bio).first
      game.process_action(Engine::Action::SellShares.new(player('b'), shares: bundle.shares,
                                                                      share_price: bundle.price_per_share,
                                                                      percent: bundle.percent))

      expect(game.exception).to be_nil
      expect(player('b').loans.size).to eq(3)
      expect(player('b').cash).to eq(65)
      expect(game.round.active_step).to be_a(Engine::Game::G1892CT::Step::RepayLoans)
    end

    it 'moves the BIO down for a share sold to pay interest, before its interest move' do
      take_loans_in_first_loan_round('b' => 3)
      give_bio_share(player('b'))
      set_cash(player('b'), 5)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      bundle = game.bundles_for_corporation(player('b'), bio).first
      game.process_action(Engine::Action::SellShares.new(player('b'), shares: bundle.shares,
                                                                      share_price: bundle.price_per_share,
                                                                      percent: bundle.percent))

      expect(game.exception).to be_nil
      expect(bank_round_messages).to include("BIO's share price moves down from 90 L to 82 L",
                                             "BIO's share price moves down from 82 L to 75 L")
      expect(bio.share_price.coordinates).to eq([2, 0])
      expect(bio.par_price).to eq(bio.share_price)
    end

    it 'leaves a player who cannot raise the interest only the choice to declare bankruptcy' do
      take_loans_in_first_loan_round('b' => 3)
      set_cash(player('b'), 5)
      allow(game).to receive(:can_take_emergency_loan?).and_return(false)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      expect(game.current_entity).to eq(player('b'))
      expect(game.round.active_step.actions(player('b'))).to eq(%w[bankrupt])
      expect(game.can_go_bankrupt?(player('b'), nil)).to be(true)
      expect(player('b').bankrupt).to be_falsy
      expect(game.finished).to be(false)

      game.process_action(Engine::Action::Bankrupt.new(player('b')))

      expect(game.exception).to be_nil
      expect(player('b').bankrupt).to be(true)
      expect(bank_round_messages).to include('b pays 5 L of 30 L Open-Term interest to the BIO',
                                             'BIO collected 5 L interest and pays a dividend of 0 L (0 L per share)')
      expect(game.finished).to be(false)
    end

    it 'ends the game once a second player is eliminated, after the dividend' do
      take_loans_in_first_loan_round('b' => 3, 'c' => 3)
      set_cash(player('b'), 5)
      set_cash(player('c'), 5)
      allow(game).to receive(:can_take_emergency_loan?).and_return(false)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)
      expect(game.game_ending_description).to be_nil

      game.process_action(Engine::Action::Bankrupt.new(game.current_entity))

      expect(game.finished).to be(false)
      expect(game.game_ending_description).to be_nil

      game.process_action(Engine::Action::Bankrupt.new(game.current_entity))

      expect(game.finished).to be(true)
      expect(bank_round_messages).to include(a_string_starting_with('BIO collected 10 L interest'))
      expect(game.game_ending_description).to eq('Bankruptcy')
      expect(game.result.keys).to eq([player('a'), player('c'), player('b')].map(&:id))
    end

    it 'rejects bankruptcy while a player can still sell shares or take a loan' do
      take_loans_in_first_loan_round('b' => 3)
      set_cash(player('b'), 5)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      expect(game.round.actions_for(player('b'))).not_to include('bankrupt')
      expect(game.can_go_bankrupt?(player('b'), nil)).to be(false)

      game.process_action(Engine::Action::Bankrupt.new(player('b')))

      expect(game.exception).to be_a(Engine::GameError)
      expect(player('b').bankrupt).to be_falsy
    end

    it 'scores players as cash plus certificate values minus 100 per loan' do
      take_loans_in_first_loan_round('b' => 3)
      give_bio_share(player('b'))

      expect(game.player_value(player('b'))).to eq(player('b').cash + 90 - 300)
    end

    it 'lets borrowers repay loans with cash, skipping players without loans' do
      take_loans_in_first_loan_round('b' => 3)
      give_bio_share(player('b'))
      set_cash(player('b'), 271)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      step = game.round.active_step
      expect(game.current_entity).to eq(player('b'))
      expect(game.round.actions_for(player('b'))).to include('sell_shares', 'choose', 'pass')
      expect(step.choices.keys).to eq(%w[1 2])

      choose(2)

      expect(player('b').loans.size).to eq(1)
      expect(player('b').cash).to eq(42)
      expect(game.bio_loans_taken).to eq(1)
      expect(bank_round_messages).to include('b repays 2 loans to the BIO for 200 L')
      expect(game.current_entity).to eq(player('b'))

      pass_turn
      expect(round_name).to eq('Loan')
    end

    it 'gives each borrower one turn in player order, then moves to the Loan Round' do
      take_loans_in_first_loan_round('b' => 2, 'c' => 2)
      set_cash(player('b'), 1000)
      set_cash(player('c'), 1000)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)
      pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::RepayLoans)

      expect(game.current_entity).to eq(player('b'))
      choose(1)
      expect(game.current_entity).to eq(player('b'))
      pass_turn

      expect(game.current_entity).to eq(player('c'))
      choose(1)
      pass_turn

      expect(round_name).to eq('Loan')
      expect(player('b').loans.size).to eq(1)
      expect(player('c').loans.size).to eq(1)
    end

    it 'moves to the Loan Round after one round of passes' do
      take_loans_in_first_loan_round('b' => 2, 'c' => 2)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)
      pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::RepayLoans)

      pass_turn
      pass_turn

      expect(round_name).to eq('Loan')
    end

    it 'leaves the Priority Deal unchanged through the Bank Round' do
      take_loans_in_first_loan_round('b' => 2, 'c' => 1)
      set_cash(player('c'), 1000)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)
      order = game.players.dup
      holder = game.send(:priority_deal_player)
      pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::RepayLoans)

      pass_turn
      choose(1)

      expect(round_name).to eq('Loan')
      expect(game.players).to eq(order)
      expect(game.round.entities.first).to eq(holder)
      expect(game.send(:priority_deal_player)).to eq(holder)
    end

    it 'passes the Priority Deal to the next player when its holder is eliminated in the Bank Round' do
      take_loans_in_first_loan_round('a' => 3, 'b' => 3, 'c' => 3)
      holder = player('b')
      successor = player('c')
      pass_turn
      set_cash(holder, 5)
      allow(game).to receive(:can_take_emergency_loan?).and_return(false)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      expect(game.send(:priority_deal_player)).to eq(holder)
      expect(game.current_entity).to eq(holder)
      game.process_action(Engine::Action::Bankrupt.new(holder))
      pass_turn until game.round.is_a?(Engine::Game::G1892CT::Round::Loan)

      expect(holder.bankrupt).to be(true)
      expect(game.round.entities.first).to eq(successor)
      expect(game.send(:priority_deal_player)).to eq(successor)
    end

    it 'logs the prime rate and margin falling when loans are repaid' do
      take_loans_in_first_loan_round('b' => 5, 'c' => 1)
      set_cash(player('b'), 1000)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)
      pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::RepayLoans)

      expect(game.current_entity).to eq(player('b'))
      choose(2)

      expect(game.log.map(&:message).last(3)).to eq(['b repays 2 loans to the BIO for 200 L',
                                                     'Prime rate falls from 10% to 5%',
                                                     "b's margin falls from 12% to 5%"])
    end

    it 'ends the repayment turn once a player has repaid every loan' do
      take_loans_in_first_loan_round('b' => 1, 'c' => 1)
      set_cash(player('b'), 105)
      pass_until_round(Engine::Game::G1892CT::Round::Bank)

      expect(game.current_entity).to eq(player('b'))
      choose(1)

      expect(player('b').loans).to be_empty
      expect(game.current_entity).to eq(player('c'))

      pass_turn
      expect(round_name).to eq('Loan')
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
      expect(game.log.map(&:message)).not_to include('ENR is sold out and moves up once')
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }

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
      expect(messages.last(2)).to eq(['a takes 3 loans from the BIO and receives 300 L',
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
      expect(messages.last(2)).to eq(['b takes 1 loan from the BIO and receives 100 L',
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

      it 'offers no more than two Short-Term Loans in total across the Loan Rounds of a Game Round' do
        bid_short_term_loan(0, 105)
        pass_all
        place_company('ATCo')
        pass_until_round(Engine::Game::G1892CT::Round::Loan)
        expect(game.short_term_loan_slots.size).to eq(1)
        expect(messages[messages.index('-- Loan Round 1.2 --') + 1]).to eq('1 Short-Term Loan offered in this Loan Round')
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
        expect(messages.last).to eq('b bids 115 L on Short-Term Loan 1')
      end

      {
        [[0, 100]] => 'Bid must be at least 105 L',
        [[0, 110], [0, 110]] => 'Bid must be at least 115 L',
        [[0, 107]] => 'Bids must be multiples of 5 L',
      }.each do |bids, message|
        it "rejects the bids #{bids.map(&:last).join(', ')} with '#{message}'" do
          bids.each { |slot, price| bid_short_term_loan(slot, price) }

          expect(game.exception.message).to eq(message)
        end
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
        expect(messages).to include(
          'a wins 2 Short-Term Loans, receives 200 L and will return 225 L in the next Bank Round',
        )
        expect(game.round).to be_a(Engine::Round::Stock)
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

        expect(game.player_card_extra_rows(players[0])[1]).to eq(['ST Loans 2', '230 L'])
      end

      it 'shows no Short-Term Loans on the player card when none are held' do
        expect(game.player_card_extra_rows(players[0])[1]).to eq(['ST Loans 0', '0 L'])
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
      expect(game.player_card_extra_rows(players[0]).first).to eq(['OT Loans 8/5', '42% 336 L'])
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
      expect(game.round).to be_a(Engine::Game::G1892CT::Round::Loan)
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
      expect(game.player_card_extra_rows(players[0]).first).to eq(['OT Loans 0/5', '5% 0 L'])

      take_loans(3)

      expect(game.prime_rate).to eq(5)
      expect(game.player_interest_rate(players[0])).to eq(10)
      expect(game.player_card_extra_rows(players[0]).first).to eq(['OT Loans 3/5', '10% 30 L'])
    end

    it 'caps the interest rate at 70%' do
      players[1].loans.concat(game.loan_pool.pop(30))
      players[0].loans.concat(game.loan_pool.pop(10))

      expect(game.prime_rate).to eq(50)
      expect(game.player_interest_rate(players[0])).to eq(70)
      expect(game.player_interest_owed(players[0])).to eq(700)
      expect(game.interest_description(players[0])).to eq('10 loans at 50%+40%, capped at 70%')
      expect(game.player_card_extra_rows(players[0]).first).to eq(['OT Loans 10/5', '70% 700 L'])

      players[0].loans.pop(5)

      expect(game.player_interest_rate(players[0])).to eq(62)
      expect(game.interest_description(players[0])).to eq('5 loans at 50%+12%')
      expect(game.player_card_extra_rows(players[0]).first).to eq(['OT Loans 5/5', '62% 310 L'])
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
end

# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }

  describe 'bank round' do
    let(:bio) { game.bio }

    def give_bio_share(holder)
      share = bio.shares_of(bio).reject(&:president).first
      game.share_pool.transfer_shares(Engine::ShareBundle.new(share), holder)
    end

    def bank_round_messages
      messages_since('-- Bank Round')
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
        expect(messages).to include('-- WWI: the BIO CMV moves one step left, and interest in the next '\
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

        expect(messages).not_to include('WWI: no Loan Round during the Black phase')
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

      it 'does not count certs of corporations in the multiple buy spaces towards the cert limit' do
        share_price = game.stock_market.market.flatten.compact.find { |sp| sp.type == :multiple_buy }
        corporation = game.corporations.first
        corporation.share_price = share_price

        expect(corporation.counts_for_limit).to be(false)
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
        expect(game.player_card_extra_rows(player('b')).first).to eq(['OT Loans 3/5', '15% 45 L'])
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(bank_round_messages).to include('WWI: interest is charged at 10% instead of the 5% Prime',
                                               'b owes 45 L interest (3 loans at 10%+5%)',
                                               'c owes 10 L interest (1 loan at 10%+0%)')
        expect(bank_round_messages).not_to include("BIO's share price moves down from 90 L to 82 L")
        expect(game.wwi_status).to eq('WWI: interest is charged at 10% (Prime one step up from 5%).')

        pass_until_round(Engine::Game::G1892CT::Round::Stock)

        expect(game.wwi?).to be(false)
        expect(messages).to include('WWI: war is over, interest rate reverted to the 5% Prime')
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
      expect(step.player_status(player('b')))
        .to eq('b owes 30 L interest and has 5 L, and must sell shares or take loans to pay it.')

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
      expect(game.round.active_step.player_status(player('b')))
        .to eq('b owes 30 L interest and has 5 L, but cannot sell shares or take loans to pay it.')
      expect(game.can_go_bankrupt?(player('b'), nil)).to be(true)
      expect(player('b').bankrupt).to be_falsy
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
      expect(game.game_ending_description).to eq('Last player standing')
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
      expect(step.player_status(player('b'))).to eq('b holds 3 loans and has 242 L')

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

      expect(messages.last(3)).to eq(['b repays 2 loans to the BIO for 200 L',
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
end

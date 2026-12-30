# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:players) { %w[a b c] }
  let(:fixed) { true }
  let(:extra_rules) { [] }
  let(:optional_rules) { (fixed ? [:fix_prime_rate] : []) + extra_rules }
  let(:game) { described_class.new(players, seed: 1, optional_rules: optional_rules) }
  let(:bank_round) { Engine::Game::G1892CT::Round::Bank }
  let(:loan_round) { Engine::Game::G1892CT::Round::Loan }
  let(:enr) { game.corporation_by_id('ENR') }

  let(:bank_round_fixed) { 'Prime Rate fixed for this Bank Round: ' }
  let(:operating_fixed) { 'Prime Rate fixed for this Operating Round set: ' }

  def fixing_messages
    messages.grep(/\APrime Rate fixed for this /)
  end

  def kept_messages
    messages.grep(/\AThe Prime Rate stays fixed at /)
  end

  def bank_round_messages
    messages_since('-- Bank Round')
  end

  def owes(name)
    bank_round_messages.find { |message| message.start_with?("#{name} owes ") }
  end

  def card_interest(name)
    game.player_card_extra_rows(player(name)).first.last
  end

  def start_operating(counts)
    take_loans_in_first_loan_round(counts)
    start_in_stock_round(enr)
    pass_until_round(Engine::Round::Operating)
  end

  def next_operating_round_set
    pass_until_round(bank_round)
    pass_until_round(Engine::Round::Operating)
  end

  def bankrupt_current_player
    process!(Engine::Action::Bankrupt.new(game.current_entity))
  end

  it 'is an optional rule preselected on game creation' do
    rule = described_class::OPTIONAL_RULES.find { |r| r[:sym] == :fix_prime_rate }

    expect(rule[:default]).to be(true)
    expect(rule[:short_name]).to eq('Fixed Prime Rate')
  end

  describe 'fixing points' do
    it 'fixes nothing before the first Operating Round set' do
      take_loans_until_stock_round('b' => 5)

      expect(game.fixed_prime_rate).to be_nil
      expect(game.interest_prime_rate).to eq(10)
      expect(fixing_messages).to be_empty
    end

    it 'fixes the rate after the Auction Round, before the first Operating Round header' do
      start_operating('b' => 3)

      expect(game.fixed_prime_rate).to eq(5)
      expect(game.fixed_prime_period).to eq('Operating Round set')
      fixing = messages.index("#{operating_fixed}5%")
      expect(messages[fixing - 1]).to eq('No items were auctioned in the Auction Round => Operating Rounds')
      expect(messages[fixing + 1]).to start_with('-- Operating Round 1.1')
    end

    it 'fixes the rate for a skipped Operating Round set too' do
      take_loans_in_first_loan_round('b' => 5)
      pass_until_round(bank_round)

      expect(fixing_messages).to eq(["#{operating_fixed}10%", "#{bank_round_fixed}10%"])
    end

    it 'fixes the rate right after the Bank Round header and releases it after the BIO dividend' do
      start_operating('b' => 3)
      pass_until_round(bank_round)

      start = messages.index('-- Bank Round 1 --')
      expect(messages[start + 1]).to eq("#{bank_round_fixed}5%")
      expect(game.round.active_step).to be_a(Engine::Game::G1892CT::Step::RepayLoans)
      expect(game.fixed_prime_rate).to be_nil
      expect(game.interest_prime_rate).to eq(5)
    end

    it 'picks up the loans of several Loan Rounds at the start of the Operating Round set' do
      take_loans_until_stock_round('b' => 3)
      place_company('ATCo')
      pass_until_round(loan_round)
      take_loans_until_stock_round('b' => 2)
      start_in_stock_round(enr)
      pass_until_round(Engine::Round::Operating)

      expect(messages.count { |message| message.start_with?('-- Loan Round 1.') }).to eq(2)
      expect(fixing_messages).to eq(["#{operating_fixed}10%"])
      expect(game.interest_prime_rate).to eq(10)
    end

    it 'fixes every Bank Round and every Operating Round set' do
      start_operating('b' => 3)
      pass_until_round(bank_round)
      pass_until_round(Engine::Round::Operating)
      pass_until_round(bank_round)

      expect(fixing_messages).to eq(["#{operating_fixed}5%", "#{bank_round_fixed}5%",
                                     "#{operating_fixed}5%", "#{bank_round_fixed}5%"])
    end

    context 'without the optional rule' do
      let(:fixed) { false }

      it 'never fixes the rate' do
        start_operating('b' => 3)
        pass_until_round(bank_round)
        pass_until_round(Engine::Round::Operating)
        pass_until_round(bank_round)

        expect(game.fix_prime_rate?).to be(false)
        expect(game.fixed_prime_rate).to be_nil
        expect(fixing_messages).to be_empty
        expect(kept_messages).to be_empty
      end
    end
  end

  describe 'during the Bank Round' do
    shared_examples 'a Prime rise before a later payer' do |fixed_owed, live_owed|
      it 'charges the later payer the rate fixed at the start of the Bank Round' do
        cause_prime_rise

        expect(game.prime_rate).to eq(10)
        expect(owes('c')).to eq("c owes #{fixed_owed}")
        expect(kept_messages).to include('The Prime Rate stays fixed at 5% for this Bank Round')
      end

      it 'fixes the raised rate at the start of the next Operating Round set' do
        cause_prime_rise
        fixings = fixing_messages.size
        pass_turn until fixing_messages.size > fixings

        expect(fixing_messages[fixings]).to eq("#{operating_fixed}10%")
      end

      context 'without the optional rule' do
        let(:fixed) { false }

        it 'charges the later payer the raised rate' do
          cause_prime_rise

          expect(game.prime_rate).to eq(10)
          expect(owes('c')).to eq("c owes #{live_owed}")
          expect(kept_messages).to be_empty
        end
      end
    end

    context 'when an earlier payer takes an emergency loan' do
      def cause_prime_rise
        take_loans_in_first_loan_round('b' => 3, 'c' => 1)
        set_cash(player('b'), 5)
        pass_until_round(bank_round)
        raise 'b expected to pay first' unless game.current_entity == player('b')

        choose('loan')
      end

      it_behaves_like 'a Prime rise before a later payer',
                      '5 L interest (1 loan at 5%+0%)', '10 L interest (1 loan at 10%+0%)'

      it 'keeps the margin and rate the earlier payer owed when the collection started' do
        cause_prime_rise

        expect(owes('b')).to eq('b owes 30 L interest (3 loans at 5%+5%)')
        expect(messages).to include('b pays 30 L interest to the BIO')
      end
    end

    context 'when an earlier payer goes bankrupt and the angry BIO removes a loan' do
      def cause_prime_rise
        take_loans_in_first_loan_round('b' => 3, 'c' => 1)
        set_cash(player('b'), 5)
        allow(game).to receive(:can_take_emergency_loan?).and_return(false)
        pass_until_round(bank_round)
        raise 'b expected to pay first' unless game.current_entity == player('b')

        bankrupt_current_player
      end

      it_behaves_like 'a Prime rise before a later payer',
                      '5 L interest (1 loan at 5%+0%)', '10 L interest (1 loan at 10%+0%)'

      it 'charges the bankrupt player the interest owed at the fixed rate' do
        cause_prime_rise

        expect(messages).to include('b pays 5 L of 30 L Open-Term interest to the BIO',
                                    'The angry BIO removes 1 loan from the pool')
      end
    end

    context 'when a resigning player triggers the angry BIO' do
      let(:extra_rules) { [:allow_resignation] }

      def cause_prime_rise
        take_loans_until_stock_round('a' => 3, 'c' => 1)
        process!(Engine::Action::ProgramResign.new(player('a')))
        pass_turn until game.current_entity == player('c')
        set_cash(player('a'), 0)
        pass_until_round(bank_round)
      end

      it_behaves_like 'a Prime rise before a later payer',
                      '5 L interest (1 loan at 5%+0%)', '10 L interest (1 loan at 10%+0%)'

      it 'fixes the rate before the resignation and charges the resigning player at it' do
        cause_prime_rise

        start = messages.index('-- Bank Round 1 --')
        expect(messages[start + 1]).to eq("#{bank_round_fixed}5%")
        expect(messages[start + 2]).to eq('-- a resigns and is eliminated from the game --')
        expect(messages).to include('a pays 0 L of 30 L Open-Term interest to the BIO')
      end
    end

    it 'shows the fixed rate on the player card during the collection and the live one afterwards' do
      take_loans_in_first_loan_round('b' => 3, 'c' => 1)
      set_cash(player('b'), 5)
      set_cash(player('c'), 0)
      allow(game).to receive(:can_take_emergency_loan?).and_return(false)
      pass_until_round(bank_round)
      bankrupt_current_player

      expect(game.current_entity).to eq(player('c'))
      expect(card_interest('c')).to eq('5% 5 L')
      expect(game.bio_projected_interest).to eq(5)
      expect(game.prime_rate_status).to eq('Interest is charged at the 5% Prime Rate fixed for this Bank Round.')
    end

    it 'shows the live rate on the player card in the repayment sub-round' do
      take_loans_in_first_loan_round('b' => 5, 'c' => 1)
      set_cash(player('b'), 1000)
      pass_until_round(bank_round)
      pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::RepayLoans)
      choose(2)

      expect(messages.last(3)).to eq(['b repays 2 loans to the BIO for 200 L',
                                      'Prime rate falls from 10% to 5%',
                                      "b's margin falls from 12% to 5%"])
      expect(card_interest('c')).to eq('5% 5 L')
      expect(game.prime_rate_status).to be_nil
    end
  end

  describe 'during the Operating Round set' do
    let(:players) { %w[a b c d] }

    before { start_operating('b' => 3, 'c' => 1) }

    it 'charges an elimination the rate fixed at the start of the set after a loan raises Prime' do
      game.take_loans!(player('d'), 1)

      expect(messages.last(2)).to eq(['Prime rate rises from 5% to 10%',
                                      'The Prime Rate stays fixed at 5% for this Operating Round set'])
      set_cash(player('b'), 0)
      game.eliminate_player!(player('b'))

      expect(messages).to include('b pays 0 L of 30 L Open-Term interest to the BIO')
    end

    it 'charges a second elimination of the set the same fixed rate after the angry BIO raised Prime' do
      set_cash(player('b'), 0)
      set_cash(player('c'), 0)
      game.take_loans!(player('d'), 4)
      game.eliminate_player!(player('c'))
      expect(game.prime_rate).to eq(15)

      game.eliminate_player!(player('b'))

      expect(messages).to include('c pays 0 L of 5 L Open-Term interest to the BIO',
                                  'b pays 0 L of 30 L Open-Term interest to the BIO')
      expect(kept_messages.last).to eq('The Prime Rate stays fixed at 5% for this Operating Round set')
    end

    it 'forecasts the next Bank Round at the live rate on the player card and the BIO' do
      game.take_loans!(player('d'), 1)

      expect(game.interest_prime_rate).to eq(5)
      expect(card_interest('b')).to eq('15% 45 L')
      expect(game.bio_projected_interest).to eq(45 + 10 + 10)
    end

    it 'fixes the raised rate at the start of the next Bank Round' do
      game.take_loans!(player('d'), 1)
      pass_until_round(bank_round)

      expect(fixing_messages.last).to eq("#{bank_round_fixed}10%")
      expect(owes('b')).to eq('b owes 45 L interest (3 loans at 10%+5%)')
    end

    context 'without the optional rule' do
      let(:fixed) { false }

      it 'charges an elimination the live rate' do
        game.take_loans!(player('d'), 1)
        set_cash(player('b'), 0)
        game.eliminate_player!(player('b'))

        expect(messages).to include('b pays 0 L of 45 L Open-Term interest to the BIO')
        expect(kept_messages).to be_empty
      end
    end
  end

  describe 'with WWI' do
    let(:declared) { a_string_starting_with('-- WWI: the BIO CMV moves one step left') }
    let(:over) { a_string_starting_with('-- WWI: the war is over') }

    before { start_operating('b' => 3) }

    context 'when the Black phase starts during the Operating Round set' do
      before { advance_to_phase('F') }

      it 'keeps the rate fixed for the set and notes it after the declaration' do
        expect(game.wwi?).to be(true)
        expect(game.interest_prime_rate).to eq(5)
        expect(game.current_interest_prime_rate).to eq(10)
        expect(messages.last).to eq('The Prime Rate stays fixed at 5% for this Operating Round set')
        expect(messages[-3]).to match(declared)
      end

      it 'forecasts the next Bank Round with the WWI step on the player card' do
        expect(card_interest('b')).to eq('15% 45 L')
      end

      it 'fixes the next Bank Round one step up, without the separate WWI line' do
        pass_until_round(bank_round)

        expect(fixing_messages.last).to eq("#{bank_round_fixed}10% (WWI: Prime one step up from 5%)")
        expect(owes('b')).to eq('b owes 45 L interest (3 loans at 10%+5%)')
        expect(bank_round_messages).not_to include(a_string_starting_with('WWI: interest is charged'))
      end

      it 'states the fixed WWI rate during the Bank Round collection' do
        set_cash(player('b'), 0)
        pass_until_round(bank_round)

        expect(game.prime_rate_status)
          .to eq('WWI: Interest is charged at the 10% Prime Rate fixed for this Bank Round (Prime one step up).')
      end

      it 'fixes the next Operating Round set one step up while the war goes on' do
        next_operating_round_set

        expect(game.wwi?).to be(true)
        expect(fixing_messages.last).to eq("#{operating_fixed}10% (WWI: Prime one step up from 5%)")
      end

      context 'when the Grey phase ends the war during a later Operating Round set' do
        before do
          next_operating_round_set
          advance_to_phase('G')
        end

        it 'keeps the WWI step for the rest of the set' do
          expect(game.wwi?).to be(false)
          expect(game.interest_prime_rate).to eq(10)
          expect(game.current_interest_prime_rate).to eq(5)
          expect(messages.last).to eq('The Prime Rate stays fixed at 10% for this Operating Round set')
          expect(messages[-2]).to match(over)
        end

        it 'fixes the next Bank Round without the WWI step' do
          pass_until_round(bank_round)

          expect(fixing_messages.last).to eq("#{bank_round_fixed}5%")
          expect(owes('b')).to eq('b owes 30 L interest (3 loans at 5%+5%)')
        end
      end
    end

    context 'when the Black and Grey phases start in the same Operating Round set' do
      before do
        advance_to_phase('F')
        advance_to_phase('G')
      end

      it 'fixes the Bank Round one step up' do
        pass_until_round(bank_round)

        expect(fixing_messages.last).to eq("#{bank_round_fixed}10% (WWI: Prime one step up from 5%)")
        expect(owes('b')).to eq('b owes 45 L interest (3 loans at 10%+5%)')
      end

      it 'ends the war before fixing the next Operating Round set' do
        next_operating_round_set

        fixing = messages.rindex("#{operating_fixed}5%")
        expect(fixing).to be > messages.index { |message| message.start_with?('-- WWI: the war is over') }
        expect(messages[fixing + 1]).to start_with('-- Operating Round 2.1')
        expect(game.interest_prime_rate).to eq(5)
      end
    end

    context 'without the optional rule' do
      let(:fixed) { false }

      it 'applies the WWI step at once and logs it at the Bank Round' do
        advance_to_phase('F')

        expect(game.interest_prime_rate).to eq(10)
        expect(kept_messages).to be_empty

        pass_until_round(bank_round)

        expect(bank_round_messages).to include('WWI: interest is charged at 10% instead of the 5% Prime')
        expect(game.prime_rate_status).to eq('WWI: interest is charged at 10% (Prime one step up from 5%).')
      end

      it 'drops the WWI step at once when the Grey phase ends the war' do
        advance_to_phase('F')
        next_operating_round_set
        advance_to_phase('G')

        expect(game.interest_prime_rate).to eq(5)
        expect(kept_messages).to be_empty
      end
    end
  end
end

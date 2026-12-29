# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:game) { described_class.new(%w[a b c], seed: 1) }
  let(:bio) { game.bio }

  describe 'WWI' do
    let(:declared) do
      '-- WWI: the BIO CMV moves one step left; until the war is over, interest is charged at Prime one step up, '\
        'no Loan Round is played and new Corps start without an Investor Private --'
    end
    let(:extended) do
      'WWI: the Grey phase started in the same Operating Round set as the Black phase, '\
        'so the war lasts until the next Operating Round set'
    end
    let(:over) do
      '-- WWI: the war is over; interest is charged at the 5% Prime, Loan Rounds resume '\
        'and new Corps may start with an Investor Private --'
    end
    let(:no_loan_round) { 'WWI: no Loan Round during the war' }

    def bank_round_messages
      messages_since('-- Bank Round')
    end

    def loan_rounds_in_turn(turn)
      messages.count { |message| message.start_with?("-- Loan Round #{turn}.") }
    end

    def start_operating
      take_loans_in_first_loan_round('b' => 3)
      start_in_stock_round(game.corporation_by_id('ENR'))
      pass_until_round(Engine::Round::Operating)
    end

    def next_operating_round_set
      pass_until_round(Engine::Game::G1892CT::Round::Bank)
      pass_until_round(Engine::Round::Operating)
    end

    def bid_in_stock_round(corporation)
      price = game.round_up_to_bid_multiple(134)
      process!(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: price))
    end

    def float_in_stock_round(corporation)
      share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
      bid_in_stock_round(corporation)
      game.close_auctions!
      game.start_corporation!(game.pending_presidents_shares.first, share_price)
    end

    def auction_atco_then_pass_until_round(klass)
      pass_all
      place_company('ATCo')
      pass_until_round(Engine::Game::G1892CT::Round::Auction)
      yield
      pass_until_round(klass)
    end

    it 'is declared when the Black phase starts and moves the BIO CMV one step left immediately' do
      expect(game.wwi?).to be(false)
      expect(game.banque_imperiale_ottomane_notice).to be_nil
      advance_to_phase('F')

      expect(game.wwi?).to be(true)
      expect(game.banque_imperiale_ottomane_notice).to eq('WWI')
      expect(bio.share_price.price).to eq(82)
      expect(messages).to include(declared, "BIO's share price moves down from 90 L to 82 L")
    end

    it 'is not declared again by later phases' do
      advance_to_phase('F')
      game.end_wwi!
      advance_to_phase('G')

      expect(game.wwi?).to be(false)
      expect(bio.share_price.price).to eq(82)
      expect(messages.count(declared)).to eq(1)
      expect(messages).not_to include(extended)
    end

    it 'opens the black 100 Corp Start space in the Black and Grey phases, also after the war' do
      wwi_space = game.stock_market.market[3][5]
      expect([wwi_space.price, wwi_space.type]).to eq([100, :par_1])
      expect(game.available_par_prices.map(&:price)).to eq([95, 80, 67])

      advance_to_phase('F')
      expect(game.available_par_prices.map(&:price)).to eq([100, 95, 80, 67])

      game.end_wwi!
      advance_to_phase('I')
      expect(game.available_par_prices).to include(wwi_space)
    end

    it 'offers the WWI Corp Start space in auction par only when the bid covers it' do
      corporation = game.corporation_by_id('ENR')
      advance_to_phase('F')

      expect(game.auction_par_prices(corporation, 200).map(&:price)).to eq([100, 95, 80, 67])
      expect(game.auction_par_prices(corporation, 199).map(&:price)).to eq([95, 80, 67])
    end

    it 'skips a Loan Round after an Auction Round in the Black phase' do
      auction_atco_then_pass_until_round(Engine::Round::Stock) { advance_to_phase('F') }

      auctioned = messages.rindex('Items were auctioned in the Auction Round => Loan Round')
      expect(messages[auctioned + 1]).to eq(no_loan_round)
      expect(messages[auctioned + 2]).to eq('-- Stock Round 1.2 --')
      expect(loan_rounds_in_turn(1)).to eq(1)
    end

    it 'skips a Loan Round after an Auction Round when the Grey phase started in the same Game Round' do
      auction_atco_then_pass_until_round(Engine::Round::Stock) { advance_to_phase('G') }

      expect(game.wwi?).to be(true)
      expect(messages).to include(extended, no_loan_round)
      expect(loan_rounds_in_turn(1)).to eq(1)
    end

    context 'when the Grey phase starts in the same Operating Round set as the Black phase' do
      before do
        start_operating
        advance_to_phase('F')
        advance_to_phase('G')
      end

      it 'continues the war and moves the BIO CMV only once' do
        expect(game.wwi?).to be(true)
        expect(game.banque_imperiale_ottomane_notice).to eq('WWI')
        expect(bio.share_price.price).to eq(82)
        expect(messages).to include(declared, extended)
        expect(messages).not_to include(over)
      end

      it 'logs the extension once when further phases start in the same Operating Round set' do
        advance_to_phase('H')

        expect(game.wwi?).to be(true)
        expect(messages.count(extended)).to eq(1)
        expect(messages).not_to include(over)
      end

      it 'charges interest at Prime one step up in the Bank Round' do
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(bank_round_messages).to include('WWI: interest is charged at 10% instead of the 5% Prime',
                                               'b owes 45 L interest (3 loans at 10%+5%)')
        expect(game.wwi_status).to eq('WWI: interest is charged at 10% (Prime one step up from 5%).')
      end

      it 'skips the Loan Round of the next Game Round' do
        pass_until_round(Engine::Round::Stock)

        expect(game.turn).to eq(2)
        expect(game.wwi?).to be(true)
        expect(game.banque_imperiale_ottomane_notice).to eq('WWI')
        expect(messages).to include(no_loan_round)
        expect(loan_rounds_in_turn(2)).to eq(0)
      end

      it 'starts Corps without an Investor Private in the next Stock Round' do
        pass_until_round(Engine::Round::Stock)
        float_in_stock_round(game.corporation_by_id('DHR'))

        expect(game.pending_investor_corporation).to be_nil
        expect(messages).to include('WWI: DHR starts without an Investor Private')
      end

      it 'is still at war in the Auction Round of the next Game Round' do
        pass_until_round(Engine::Round::Stock)
        bid_in_stock_round(game.corporation_by_id('DHR'))
        pass_until_round(Engine::Game::G1892CT::Round::Auction)

        expect(game.turn).to eq(2)
        expect(game.wwi?).to be(true)
      end

      it 'ends the war when the next Operating Round set starts' do
        next_operating_round_set

        expect(game.turn).to eq(2)
        expect(game.wwi?).to be(false)
        expect(game.wwi_status).to be_nil
        expect(game.banque_imperiale_ottomane_notice).to be_nil
        expect(messages.index(over)).to be > messages.index('-- Auction Round 2.1 --')
        expect(messages.index(over)).to be < messages.index('-- Operating Round 2.1 (of 2) --')
      end

      it 'charges Prime in the next Bank Round and plays the Loan Round after it' do
        next_operating_round_set
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(bank_round_messages).to include('b owes 30 L interest (3 loans at 5%+5%)')
        expect(bank_round_messages).not_to include(a_string_starting_with('WWI'))

        pass_until_round(Engine::Game::G1892CT::Round::Loan)

        expect(game.turn).to eq(3)
        expect(messages.count(no_loan_round)).to eq(1)
      end

      it 'offers the Investor Private again after the war' do
        next_operating_round_set
        pass_until_round(Engine::Round::Stock)
        corporation = game.corporation_by_id('DHR')
        float_in_stock_round(corporation)

        expect(game.turn).to eq(3)
        expect(game.pending_investor_corporation).to eq(corporation)
      end
    end

    context 'when the Black phase lasts into later Game Rounds' do
      before do
        start_operating
        advance_to_phase('F')
      end

      it 'charges interest at Prime one step up in every Bank Round of the war' do
        pass_until_round(Engine::Game::G1892CT::Round::Bank)
        expect(bank_round_messages).to include('b owes 45 L interest (3 loans at 10%+5%)')

        next_operating_round_set
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(game.turn).to eq(2)
        expect(game.wwi?).to be(true)
        expect(bank_round_messages).to include('WWI: interest is charged at 10% instead of the 5% Prime',
                                               'b owes 45 L interest (3 loans at 10%+5%)')
      end

      it 'skips every Loan Round of the war' do
        next_operating_round_set
        next_operating_round_set

        expect(game.turn).to eq(3)
        expect(game.wwi?).to be(true)
        expect(messages.count(no_loan_round)).to eq(2)
        expect(loan_rounds_in_turn(2)).to eq(0)
        expect(loan_rounds_in_turn(3)).to eq(0)
      end

      it 'ends the war as soon as the Grey phase starts' do
        next_operating_round_set
        advance_to_phase('G')

        expect(game.round).to be_a(Engine::Round::Operating)
        expect(game.wwi?).to be(false)
        expect(game.banque_imperiale_ottomane_notice).to be_nil
        expect(messages).to include(over)
        expect(messages).not_to include(extended)
        expect(bio.share_price.price).to eq(82)
      end

      it 'charges Prime in the Bank Round after the Grey phase starts and plays the next Loan Round' do
        next_operating_round_set
        advance_to_phase('G')
        pass_until_round(Engine::Game::G1892CT::Round::Bank)

        expect(bank_round_messages).to include('b owes 30 L interest (3 loans at 5%+5%)')

        pass_until_round(Engine::Game::G1892CT::Round::Loan)

        expect(game.turn).to eq(3)
        expect(messages.count(no_loan_round)).to eq(1)
      end
    end
  end
end

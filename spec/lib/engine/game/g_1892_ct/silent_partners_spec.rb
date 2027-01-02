# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:optional_rules) { [] }
  let(:game) { described_class.new(%w[a b c], seed: 1, optional_rules: optional_rules) }

  it 'leaves Silent Partners off by default' do
    option = game.class.meta::OPTIONAL_RULES.find { |rule| rule[:sym] == :silent_partners }

    expect(option).to include(short_name: 'Silent Partners', default: false)
    expect(game.companies.map(&:id)).not_to include('SP-Early', 'SP-Late')
  end

  context 'with Silent Partners enabled' do
    let(:optional_rules) { %i[core_only silent_partners] }
    let(:early) { game.company_by_id('SP-Early') }
    let(:late) { game.company_by_id('SP-Late') }
    let(:holder) { player('a') }
    let(:railway) { game.corporation_by_id('ENR') }

    it 'adds both privates even when using the Core-only private set' do
      expect(game.companies.map(&:name)).to include('Silent Partner (Early)', 'Silent Partner (Late)')
      expect([early, late].map { |company| [company.value, company.revenue, company.owner] })
        .to eq([[10, 0, game.bank], [10, 0, game.bank]])
    end

    it 'auctions Early only in Yellow and Late only in Brown and closes unsold copies at the cutoffs' do
      expect(available_syms).to include('SP-Early')
      expect(available_syms).not_to include('SP-Late')

      advance_to_phase('B')
      expect(early).to be_closed
      expect(available_syms).not_to include('SP-Early', 'SP-Late')

      advance_to_phase('C')
      expect(available_syms).not_to include('SP-Late')

      advance_to_phase('D')
      expect(available_syms).to include('SP-Late')
      expect(available_syms).not_to include('SP-Early')

      advance_to_phase('E')
      expect(available_syms).to include('SP-Late')

      advance_to_phase('F')
      expect(late).to be_closed
      expect(available_syms).not_to include('SP-Early', 'SP-Late')

      advance_to_phase('G')
      expect(available_syms).not_to include('SP-Early', 'SP-Late')
    end

    shared_examples 'a Silent Partner auction' do |sym, phase, cutoff, advance|
      it 'advances cash once to the auction winner after settlement and stays open beyond the cutoff' do
        advance_to_phase(phase)
        pass_all
        first_bidder = game.current_entity
        starting_cash = first_bidder.cash
        partner = place_company(sym, price: 15)

        expect(first_bidder.cash).to eq(starting_cash)
        expect(game.available_cash(first_bidder)).to eq(starting_cash - 15)

        pass_until_round(Engine::Game::G1892CT::Round::Auction)
        winner = game.current_entity
        winner_cash = winner.cash
        place_company(sym, price: 20)

        expect(winner).not_to eq(first_bidder)
        expect(winner.cash).to eq(winner_cash)
        expect(partner.owner).to eq(game.bank)

        pass_bidding
        expect(partner.owner).to eq(winner)
        expect(first_bidder.cash).to eq(starting_cash)
        expect(winner.cash).to eq(winner_cash - 20 + advance)
        expect(winner.loans).to be_empty
        expect(messages.grep(/receives #{advance} L from #{Regexp.escape(partner.name)}/).size).to eq(1)

        advance_to_phase(cutoff)
        expect(partner).not_to be_closed
        expect(winner.companies).to include(partner)
      end
    end

    context 'with Early on offer' do
      include_examples 'a Silent Partner auction', 'SP-Early', 'A', 'B', 200
    end

    context 'with Late on offer' do
      include_examples 'a Silent Partner auction', 'SP-Late', 'D', 'F', 300
    end

    it 'replays the cash advance and ownership from the auction actions' do
      pass_all
      winner = game.current_entity
      place_company('SP-Early')
      pass_until_round(Engine::Game::G1892CT::Round::Auction)
      pass_bidding

      replayed = described_class.new(
        %w[a b c], seed: 1, optional_rules: optional_rules, actions: game.actions.map(&:to_h), strict: true
      )

      expect(replayed.exception).to be_nil
      expect(replayed.company_by_id('SP-Early').owner.id).to eq(winner.id)
      expect(replayed.player_by_id(winner.id).cash).to eq(390)
    end

    it 'prevents corporate purchases in both the UI choices and the buy-company action' do
      expect(game.companies.map(&:id)).to include('SP-Early', 'SP-Late')
      [early, late].each { |company| give_company(company, holder) }
      step = Engine::Step::BuyCompany.new(game, game.round)

      expect(game.purchasable_companies(railway)).not_to include(early, late)
      [early, late].each do |company|
        action = Engine::Action::BuyCompany.new(railway, company: company, price: 10)
        expect { step.process_buy_company(action) }.to raise_error(Engine::GameError, /Cannot buy/)
        expect(company.owner).to eq(holder)
      end
    end

    describe 'final scoring' do
      [
        ['SP-Early', 990, 0, 700],
        ['SP-Early', 0, 10, -300],
        ['SP-Early', 0, 30, -320],
        ['SP-Early', 2999, 0, 2709],
        ['SP-Early', 3000, 0, 2709],
        ['SP-Late', 4499, 0, 4059],
        ['SP-Late', 4500, 0, 4059],
      ].each do |sym, cash, other_penalty, final_score|
        it "scores #{sym} with #{cash} L cash and #{other_penalty} L in other penalties as #{final_score} L" do
          expect(game.companies.map(&:id)).to include(sym)
          give_company(game.company_by_id(sym), holder)
          set_cash(holder, cash)
          holder.penalty = other_penalty

          expect(game.player_value(holder)).to eq(cash + 10 - other_penalty)
          game.end_game!(:manually_ended)

          expect(game.result.fetch(holder.id)).to eq(final_score)
          expect(game.player_value(holder)).to eq(final_score)
          expect(holder.cash).to eq(cash)
        end
      end

      [[1000, 250], [4009, 3159], [6009, 4809]].each do |unadjusted_score, final_score|
        it "scores a holder of both Partners at #{final_score} L from an unadjusted #{unadjusted_score} L" do
          expect(game.companies.map(&:id)).to include('SP-Early', 'SP-Late')
          [early, late].each { |company| give_company(company, holder) }
          set_cash(holder, unadjusted_score - 20)
          rival = player('b')
          set_cash(rival, final_score + 1)

          expect(game.result.keys.first).to eq(holder.id)
          game.end_game!(:manually_ended)

          expect(game.result.fetch(holder.id)).to eq(final_score)
          expect(game.result.keys.first).to eq(rival.id)
        end
      end

      it 'scores the last player standing after the final BIO dividend and price movement' do
        give_company(early, holder)
        bio = game.bio
        share = bio.shares_of(bio).reject(&:president).first
        game.share_pool.transfer_shares(share.to_bundle, holder)
        set_cash(holder, 2980 - share.price - early.value)
        game.players.reject { |p| p == holder }.each { |p| game.eliminate_player!(p) }
        set_cash(bio, 1000)

        expect(game.player_value(holder)).to eq(2980)
        game.pay_bio_dividend!

        expect(game.finished).to be(true)
        expect(game.game_end_reason).to eq(:last_player_standing)
        expect(game.bio_last_dividend).to eq(500)
        expect(share.price).to eq(109)
        expect(game.result.fetch(holder.id)).to eq(2745)
      end

      it 'closes a Partner held by an eliminated player and preserves the elimination score' do
        expect(game.companies.map(&:id)).to include('SP-Early')
        give_company(early, holder)

        game.eliminate_player!(holder)
        game.end_game!(:manually_ended)

        expect(early).to be_closed
        expect(game.result.fetch(holder.id)).to eq(-300_000)
      end
    end
  end
end

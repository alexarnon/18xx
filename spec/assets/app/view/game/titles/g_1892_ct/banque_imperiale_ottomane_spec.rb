# frozen_string_literal: true

require 'spec_helper'
require 'view/game/titles/g_1892_ct/banque_imperiale_ottomane'
require_relative 'helpers'

describe View::Game::G1892CT::BanqueImperialeOttomane do
  include G1892CTViewSpecHelpers

  let(:game) { Engine::Game::G1892CT::Game.new(%w[Alice Bob Carol], seed: 1) }
  let(:bio) { game.bio }
  let(:component) { described_class.new(nil, corporation: bio, game: game) }

  before do
    render_nodes_as_arrays(component)
    %i[render_title render_shares render_loans].each do |section|
      allow(component).to receive(section).and_return(section.to_s)
    end
  end

  it 'shows the last run as a dash before the first dividend' do
    expect(strings(component.render)).to include('Last Run: ', '—')
  end

  it 'shows the last dividend as the last run' do
    game.bank.spend(90, bio)
    game.pay_bio_dividend!

    expect(strings(component.render)).to include('Last Run: ', game.format_currency(40))
  end

  it 'shows the interest due now as the projected run' do
    expect(strings(component.render)).to include('Projected Run: ', game.format_currency(0))

    game.take_loans!(game.players.first, 3)

    expect(strings(component.render)).to include('Projected Run: ', game.format_currency(30))
  end

  it 'shows the notice in its own row only when there is one' do
    expect(strings(component.render)).not_to include('WWI')

    allow(game).to receive(:banque_imperiale_ottomane_notice).and_return('WWI')
    expect(strings(component.render)).to include('WWI')
  end

  it 'shows no fixed Prime Rate row while no rate is fixed' do
    expect(cells(component.render_loan_status_rows)).to eq(['Prime Rate', '5%', 'Open-Term Loans', '0/50',
                                                            'Short-Term Loans', '0'])
  end

  context 'with the Fixed Prime Rate rule' do
    let(:game) { Engine::Game::G1892CT::Game.new(%w[Alice Bob Carol], seed: 1, optional_rules: [:fix_prime_rate]) }

    it 'shows the fixed rate next to the live Prime and names the period it is fixed for' do
      game.fix_prime_rate!('Operating Round set')
      game.take_loans!(game.players.first, 5)
      rows = component.render_loan_status_rows

      expect(cells(rows).first(4)).to eq(['Prime Rate', '10%', 'Fixed Prime Rate', '5%'])
      expect(rows[1][1][:attrs][:title]).to eq('fixed for this Operating Round set')
    end
  end

  it 'lists the maximum loans for each phase colour, with the current phase in bold' do
    rows = component.render_phase_loan_limit_rows
    cells = rows.map { |row| strings(row).grep_v(/\Atd\./) }

    expect(cells).to eq([%w[Yellow 5], %w[Green 7], %w[Brown 8], %w[Black 5], %w[Gray 10]])
    expect(rows.map { |row| row[1][:style][:fontWeight] }).to eq(%w[bold normal normal normal normal])
  end
end

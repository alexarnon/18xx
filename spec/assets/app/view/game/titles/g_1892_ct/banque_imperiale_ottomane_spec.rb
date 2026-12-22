# frozen_string_literal: true

require 'spec_helper'
require 'view/game/titles/g_1892_ct/banque_imperiale_ottomane'

describe View::Game::G1892CT::BanqueImperialeOttomane do
  let(:game) { Engine::Game::G1892CT::Game.new(%w[Alice Bob Carol], seed: 1) }
  let(:bio) { game.bio }
  let(:component) { described_class.new(nil, corporation: bio, game: game) }

  def strings(node, found = [])
    case node
    when String
      found << node
    when Array
      node.each { |part| strings(part, found) }
    end
    found
  end

  before do
    allow(component).to receive(:h) { |tag, props = {}, children = nil| [tag, props, children] }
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

  it 'lists the maximum loans for each phase colour, with the current phase in bold' do
    rows = component.render_phase_loan_limit_rows
    cells = rows.map { |row| strings(row).grep_v(/\Atd\./) }

    expect(cells).to eq([%w[Yellow 5], %w[Green 7], %w[Brown 8], %w[Black 5], %w[Gray 10]])
    expect(rows.map { |row| row[1][:style][:fontWeight] }).to eq(%w[bold normal normal normal normal])
  end
end

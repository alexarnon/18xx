# frozen_string_literal: true

require 'spec_helper'
require 'view/game/titles/g_1892_ct/banque_imperiale_ottomane_digest'

describe View::Game::G1892CT::BanqueImperialeOttomaneDigest do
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

  def cells(node)
    strings(node).grep_v(/\A(td|tr|th|table)\b/)
  end

  before do
    allow(component).to receive(:h) { |tag, props = {}, children = nil| [tag, props, children] }
    allow(component).to receive(:render_title).and_return('title')
  end

  it 'shows the title, treasury and loan digest only' do
    expect(component.card_children.first).to eq('title')
    expect(cells(component.render)).not_to include('Rate', 'Player Loans', 'Margin')
  end

  it 'shows the last dividend as the last run once one has been paid' do
    expect(strings(component.render)).not_to include('Last Run: ')

    game.bank.spend(90, bio)
    game.pay_bio_dividend!

    expect(strings(component.render)).to include('Last Run: ', game.format_currency(40))
  end

  it 'shows the interest due now as the projected run' do
    expect(strings(component.render)).to include('Projected Run: ', game.format_currency(0))

    game.take_loans!(game.players.first, 3)

    expect(strings(component.render)).to include('Projected Run: ', game.format_currency(30))
  end

  it 'shows the treasury shares and price in a single row' do
    expect(cells(component.render_treasury)).to eq(['Treasury', '10', game.format_currency(90)])
  end

  it 'shows the BIO CMV as the treasury price after the CMV moves' do
    game.stock_market.move_right(bio)

    expect(cells(component.render_treasury)).to eq(['Treasury', '10', game.format_currency(bio.share_price.price)])
    expect(bio.share_price.price).not_to eq(90)
  end

  it 'shows the prime rate, loans taken of each kind and the current phase loan limit' do
    expect(cells(component.render_loan_digest)).to eq([
      'Prime Rate', "#{game.prime_rate}%",
      'Open-Term Loans', "#{game.bio_loans_taken}/#{game.bio_loan_count}",
      'Short-Term Loans', '0',
      'Loans Taken', '0',
      'Phase', 'Max Loans', 'Yellow', '5'
    ])
  end
end

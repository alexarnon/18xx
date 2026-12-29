# frozen_string_literal: true

require 'spec_helper'
require 'view/game/titles/g_1892_ct/banque_imperiale_ottomane_digest'
require_relative 'helpers'

describe View::Game::G1892CT::BanqueImperialeOttomaneDigest do
  include G1892CTViewSpecHelpers

  let(:game) { Engine::Game::G1892CT::Game.new(%w[Alice Bob Carol], seed: 1) }
  let(:bio) { game.bio }
  let(:component) { described_class.new(nil, corporation: bio, game: game) }

  before do
    render_nodes_as_arrays(component)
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

  it 'shows the treasury shares and the BIO CMV as their price in a single row' do
    game.stock_market.move_right(bio)

    expect(cells(component.render_treasury)).to eq(['Treasury', '10', game.format_currency(bio.share_price.price)])
    expect(bio.share_price.price).not_to eq(90)
  end

  it 'shows the prime rate, the open-term and short-term loans taken and the current phase loan limit' do
    expect(cells(component.render_loan_digest)).to eq([
      'Prime Rate', "#{game.prime_rate}%",
      'Open-Term Loans', "#{game.bio_loans_taken}/#{game.bio_loan_count}",
      'Short-Term Loans', '0',
      'Phase', 'Max Loans', 'Yellow', '5'
    ])
  end

  it 'keeps the short-term loans out of the open-term loan count' do
    game.players.first.short_term_loans = 2

    expect(cells(component.render_loan_digest)).to include(
      'Open-Term Loans', "#{game.bio_loans_taken}/#{game.bio_loan_count}", 'Short-Term Loans', '2'
    )
    expect(cells(component.render_loan_digest)).not_to include('Loans Taken')
  end
end

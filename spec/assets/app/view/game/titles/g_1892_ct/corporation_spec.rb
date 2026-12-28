# frozen_string_literal: true

require 'spec_helper'
require 'view/game/corporation'
require_relative 'helpers'

describe View::Game::Corporation do
  include G1892CTViewSpecHelpers

  let(:game) { Engine::Game::G1892CT::Game.new(%w[Alice Bob Carol], seed: 1) }
  let(:corporation) { game.corporation_by_id('ENR') }
  let(:component) { described_class.new(nil, corporation: corporation, game: game) }

  before do
    pass_all
    start_in_stock_round(corporation)

    render_nodes_as_arrays(component)
  end

  it 'lists the reserved shares in the share table' do
    rendered = strings(component.render_shares)

    expect(rendered).to include('Reserved', 'R 2')
  end

  it 'drops the reserved row once the reserved shares are released to the market' do
    game.release_reserved_shares!(corporation)
    rendered = strings(component.render_shares)

    expect(rendered).not_to include('Reserved')
    expect(rendered.grep(/R 2/)).to be_empty
    expect(rendered).to include('Market')
    expect(corporation.num_market_shares).to eq(2)
  end

  it 'shows the CMV as the Treasury, Reserved and Market price after the CMV moves' do
    game.stock_market.move_right(corporation)
    cmv = game.format_currency(corporation.share_price.price)
    rendered = strings(component.render_shares).grep_v(/\A(td|tr|th|table|div)\b/)

    expect(rendered[rendered.index('Treasury') + 2]).to eq(cmv)
    expect(rendered[rendered.index('Reserved') + 2]).to eq(cmv)
    expect(rendered[rendered.index('Market') + 2]).to eq(cmv)
    expect(rendered).not_to include(game.format_currency(67))
  end

  it 'does not list the reserved shares separately below the share table' do
    expect(game.corporation_show_individual_reserved_shares?(corporation)).to be(false)
  end
end

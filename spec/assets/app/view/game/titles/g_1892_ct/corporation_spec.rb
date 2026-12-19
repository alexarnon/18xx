# frozen_string_literal: true

require 'spec_helper'
require 'view/game/corporation'

describe View::Game::Corporation do
  let(:game) { Engine::Game::G1892CT::Game.new(%w[Alice Bob Carol], seed: 1) }
  let(:corporation) { game.corporation_by_id('ENR') }
  let(:component) { described_class.new(nil, corporation: corporation, game: game) }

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
    game.players.size.times { game.process_action(Engine::Action::Pass.new(game.current_entity)) }
    share_price = game.stock_market.par_prices.find { |price| price.price == 67 }
    game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 140))
    game.close_auctions!
    game.start_corporation!(game.pending_presidents_shares.first, share_price)
    game.start_investor!(corporation, 0)

    allow(component).to receive(:h) { |tag, props = {}, children = nil| [tag, props, children] }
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

  it 'does not list the reserved shares separately below the share table' do
    expect(game.corporation_show_individual_reserved_shares?(corporation)).to be(false)
  end
end

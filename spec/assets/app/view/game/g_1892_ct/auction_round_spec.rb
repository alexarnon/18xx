# frozen_string_literal: true

require 'spec_helper'
require 'view/game/g_1892_ct/auction_round'

describe View::Game::G1892CT::AuctionRound do
  let(:game) { Engine::Game::G1892CT::Game.new(%w[Alice Bob Carol], seed: 1) }
  let(:corporation) { game.corporation_by_id('ENR') }
  let(:component) { described_class.new(nil, game: game, user: nil) }

  def pass_turn
    game.process_action(Engine::Action::Pass.new(game.current_entity))
  end

  before do
    game.players.size.times { pass_turn }
    game.process_action(Engine::Action::Bid.new(game.current_entity, corporation: corporation, price: 140))
    pass_turn until game.round.active_step.is_a?(Engine::Game::G1892CT::Step::AuctionPar)

    allow(component).to receive(:h) { |tag, props = {}, children = nil| [tag, props, children] }
    allow(component).to receive(:render_ipo_input).and_return('ipo input')
    component.instance_variable_set(:@step, game.round.active_step)
    component.instance_variable_set(:@current_entity, game.current_entity)
    component.instance_variable_set(:@current_actions, game.round.active_step.current_actions)
  end

  it 'shows the par prices of the pending President share without selecting the corporation first' do
    expect(component.render_par_corporations.flatten).to include('ipo input')
  end
end

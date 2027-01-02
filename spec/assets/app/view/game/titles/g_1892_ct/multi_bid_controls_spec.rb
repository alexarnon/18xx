# frozen_string_literal: true

require 'spec_helper'
require 'view/game/titles/g_1892_ct/auction_round'
require_relative 'helpers'

describe View::Game::G1892CT::MultiBidControls do
  include G1892CTViewSpecHelpers

  let(:game) { Engine::Game::G1892CT::Game.new(%w[A B C], seed: 1, optional_rules: [:multi_bids]) }
  let(:controls) { described_class.new(nil, game: game) }
  let(:slots) { View::Game::G1892CT::AuctionSlots.new(nil, game: game, step: game.round.active_step) }
  let(:bidder) { game.current_entity }

  before do
    pass_all
    %w[PhSN ATCo CTCo].each { |id| place_company(id) }
    pass_until_round(Engine::Game::G1892CT::Round::Auction)
    pass_turn until game.current_entity == game.auction_items.first.high_bidder
    [controls, slots].each do |component|
      render_nodes_as_arrays(component)
      allow(component).to receive(:store).with(:auction_bid_draft, anything, any_args) do |_, draft, *|
        [controls, slots].each { |view| view.instance_variable_set(:@auction_bid_draft, draft) }
      end
    end
  end

  def stage(id, price)
    slots.stage_bid(Engine::Action::Bid.new(bidder, company: game.company_by_id(id), price: price))
  end

  def buttons
    grid, = controls.render[1]
    grid.last
  end

  it 'edits a pending amount once per lot and submits both prices together' do
    stage('ATCo', 60)
    stage('CTCo', 80)
    stage('ATCo', 100)
    expect(strings(controls.render)).to include('Total commitments: 200 L of 200 L')
    expect(strings(slots.render_item(game.auction_items[1]))).to include('Pending bid: 100 L', 'Update Bid')
    expect(game.auction_items.map(&:price)).to eq([20, 50, 50])
    expect(game.committed_cash(bidder)).to eq(20)

    submit = buttons.first[1].first
    expect(submit.last).to eq('Submit Bids')
    expect(controls).to receive(:process_action) { |action| process!(action) }
    submit[1][:on][:click].call
    expect(game.auction_items.map(&:price)).to eq([20, 100, 80])
    expect(game.current_entity).not_to eq(bidder)
    expect(slots.draft_bids).to be_empty
  end

  it 'keeps the current draft on an unaffordable edit' do
    stage('ATCo', 100)
    expect(slots).to receive(:store).with(:flash_opts, /Total commitments/)
    stage('CTCo', 85)
    expect(strings(controls.render)).to include('Total commitments: 120 L of 200 L')
    expect(slots.draft_bids.values.map(&:price)).to eq([100])
  end

  it 'restores Pass in the Submit column and leaves the Reset column empty on a double-click' do
    stage('ATCo', 65)
    stage('CTCo', 70)
    grid_before, = controls.render[1]
    left, right = grid_before.last
    expect(left[1].first.last).to eq('Submit Bids')
    expect(right.last).to eq('Reset Bids')
    count = game.actions.size

    reset = right[1][:on][:click]
    reset.call
    grid_after, = controls.render[1]
    expect(grid_after[1][:style]).to eq(grid_before[1][:style])
    expect(grid_after[1][:style][:gridTemplateColumns]).to eq('8rem max-content')
    expect(grid_after.last.size).to eq(1)
    expect(grid_after.last.first[1].first.first).to eq(View::Game::PassButton)
    reset.call

    expect(slots.draft_bids).to be_empty
    expect(strings(controls.render)).to include('Total commitments: 20 L of 200 L')
    expect(game.current_entity).to eq(bidder)
    expect(game.actions.size).to eq(count)
    expect(game.auction_items.map(&:price)).to eq([20, 50, 50])
  end
end

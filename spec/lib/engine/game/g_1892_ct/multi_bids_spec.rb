# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game, 'Multi Bids' do
  include G1892CTSpecHelpers

  let(:rules) { [:multi_bids] }
  let(:game) { described_class.new(%w[A B C], seed: 1, optional_rules: rules) }
  let(:bidder) { game.current_entity }

  before do
    pass_all
    %w[PhSN ATCo CTCo].each { |sym| place_company(sym) }
    pass_until_round(Engine::Game::G1892CT::Round::Auction)
    pass_turn until game.current_entity == game.auction_items.first.high_bidder
  end

  def overbid(id, price)
    Engine::Action::Bid.new(bidder, company: game.company_by_id(id), price: price)
  end

  def submit(*bids)
    process!(Engine::Action::SubmitBids.new(bidder, bids: bids))
  end

  it 'submits two overbids as one replayable turn, using the remaining cash exactly' do
    expect(game.committed_cash(bidder)).to eq(20)
    count = game.raw_actions.size
    next_player = game.round.entities[(game.round.entity_index + 1) % game.players.size]
    submit(overbid('ATCo', 100), overbid('CTCo', 80))

    expect(game.raw_actions.size).to eq(count + 1)
    expect(game.auction_items.map(&:high_bidder)).to eq([bidder] * 3)
    expect(game.committed_cash(bidder)).to eq(200)
    expect(game.current_entity).to eq(next_player)

    replay = game.clone(JSON.parse(JSON.generate(game.raw_actions))).maybe_raise!
    expect(replay.auction_items.map(&:price)).to eq([20, 100, 80])
    expect(replay.current_entity.name).to eq(next_player.name)
    expect(replay.committed_cash(replay.player_by_id(bidder.id))).to eq(200)

    pass_bidding
    expect(bidder.cash).to eq(0)
    expect(%w[PhSN ATCo CTCo].map { |id| game.company_by_id(id).owner }).to eq([bidder] * 3)
  end

  it 'rejects an aggregate overcommitment without publishing either individually affordable bid' do
    amounts = game.auction_items.map(&:price)
    expect { submit(overbid('ATCo', 100), overbid('CTCo', 85)) }
      .to raise_error(Engine::GameError, /Total commitments/)
    expect(game.auction_items.map(&:price)).to eq(amounts)
    expect(game.current_entity).to eq(bidder)
    expect(game.committed_cash(bidder)).to eq(20)
  end

  it 'accepts a single overbid' do
    submit(overbid('ATCo', 55))
    expect(game.committed_cash(bidder)).to eq(75)
    expect(game.current_entity).not_to eq(bidder)
  end

  [
    ['an empty submission', [], /at least one bid/],
    ['duplicate lots', [['ATCo', 55], ['ATCo', 60]], /one bid per lot/],
    ['a bid on a lot already led', [['ATCo', 55], ['PhSN', 25]], /already has the high bid/],
    ['a bid below the minimum', [['ATCo', 55], ['CTCo', 50]], /at least/],
    ['an invalid increment', [['ATCo', 55], ['CTCo', 56]], /multiples/],
    ['a lot outside the auction', [['2PT', 25]], /not in an auction slot/],
  ].each do |description, prices, error|
    it "rejects #{description} atomically" do
      expect { submit(*prices.map { |id, price| overbid(id, price) }) }.to raise_error(Engine::GameError, error)
      expect(game.auction_items.map(&:price)).to eq([20, 50, 50])
      expect(game.current_entity).to eq(bidder)
    end
  end

  context 'with the option off' do
    let(:rules) { [] }

    it 'keeps immediate single overbids and rejects batch submission' do
      expect(described_class::OPTIONAL_RULES.find { |rule| rule[:sym] == :multi_bids }[:default]).to be(false)
      expect(game.round.actions_for(bidder)).to include('bid')
      expect { submit(overbid('ATCo', 55)) }.to raise_error(Engine::GameError, /cannot process action submit_bids/)
    end
  end
end

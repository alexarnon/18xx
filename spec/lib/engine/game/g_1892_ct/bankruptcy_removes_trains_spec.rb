# frozen_string_literal: true

require 'spec_helper'

describe Engine::Game::G1892CT::Game do
  describe 'fixture bankruptcy_removes_trains' do
    let(:data) { JSON.parse(File.read("#{FIXTURES_DIR}/1892CT/bankruptcy_removes_trains.json")) }
    let(:bankrupt_action_ids) { data['actions'].select { |action| action['type'] == 'bankrupt' }.map { |action| action['id'] } }
    let(:before_bankruptcies) { load_at(bankrupt_action_ids.first - 1) }
    let(:after_first_bankruptcy) { load_at(bankrupt_action_ids.first) }
    let(:game) { Engine::Game.load(data, strict: true) }

    def load_at(action_id)
      Engine::Game.load(data, at_action: action_id, strict: true)
    end

    def depot_counts(game)
      game.depot.upcoming.group_by(&:name).transform_values(&:size)
    end

    def unchanged_ranks(counts)
      counts.except('3T', '2+2', '3+1')
    end

    it 'plays with Core privates and Nationalization removes trains' do
      expect(game.optional_rules).to contain_exactly(:core_only, :nationalization_removes_trains)
      expect(bankrupt_action_ids.size).to eq(2)
    end

    it 'starts the Bank Round with three trains in each of the 3T, 2+2 and 3+1 ranks' do
      expect(depot_counts(before_bankruptcies)).to include('3T' => 3, '2+2' => 3, '3+1' => 3)
      expect(before_bankruptcies.players.select(&:bankrupt)).to be_empty
    end

    it 'removes one 2+2 and one 3+1 for the Corp nationalized by the first bankruptcy, skipping the current 3T rank' do
      counts = depot_counts(after_first_bankruptcy)

      expect(after_first_bankruptcy.players.select(&:bankrupt).map(&:name)).to eq(['Player 2'])
      expect(counts).to include('3T' => 3, '2+2' => 2, '3+1' => 2)
      expect(unchanged_ranks(counts)).to eq(unchanged_ranks(depot_counts(before_bankruptcies)))
      expect(after_first_bankruptcy.log.map(&:message)).to include('ENR is nationalized at 50 L per share',
                                                                   'A 2+2 train is removed from the depot (2 left)',
                                                                   'A 3+1 train is removed from the depot (2 left)')
      expect(after_first_bankruptcy.finished).to be(false)
    end

    it 'removes one more 2+2 and 3+1 for the Corp nationalized by the second bankruptcy, four trains in all' do
      counts = depot_counts(game)
      before = depot_counts(before_bankruptcies)

      expect(counts).to include('3T' => 3, '2+2' => 1, '3+1' => 1)
      expect(unchanged_ranks(counts)).to eq(unchanged_ranks(before))
      expect(before.values.sum - counts.values.sum).to eq(4)
      expect(game.log.map(&:message)).to include('DHR is nationalized at 50 L per share',
                                                 'A 2+2 train is removed from the depot (1 left)',
                                                 'A 3+1 train is removed from the depot (1 left)')
    end

    it 'ends the game by bankruptcy after the BIO dividend of the Bank Round of the second elimination' do
      messages = game.log.map(&:message)
      dividend = messages.index { |message| message.start_with?('BIO collected 391 L interest') }

      expect(game.finished).to be(true)
      expect(game.game_end_reason).to eq(:last_player_standing)
      expect(game.players.select(&:bankrupt).map(&:name)).to contain_exactly('Player 1', 'Player 2')
      expect(game.result).to eq(7 => 125, 9 => -200_000, 8 => -300_000)
      expect(messages.index { |message| message.start_with?('-- Game over') }).to be > dividend
      expect(messages[dividend..].grep(/^-- (Loan|Stock|Auction|Operating) Round/)).to be_empty
    end
  end
end

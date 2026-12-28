# frozen_string_literal: true

require 'spec_helper'

describe Engine::Game::G1892CT::Game do
  describe 'fixture resignation_and_bankruptcy' do
    let(:data) { JSON.parse(File.read("#{FIXTURES_DIR}/1892CT/resignation_and_bankruptcy.json")) }
    let(:game) { Engine::Game.load(data, strict: true) }
    let(:resign_request_id) { action_id_of('will resign at the start of Bank Round 2') }
    let(:resignation_id) { action_id_of('Player 1 resigns and is eliminated') }
    let(:first_bankruptcy_id) { action_id_of('Player 4 is bankrupt and is eliminated') }
    let(:last_bankruptcy_id) { action_id_of('Player 3 is bankrupt and is eliminated') }

    def action_id_of(text)
      game.log.find { |entry| entry.message.include?(text) }.action_id
    end

    def load_at(action_id)
      Engine::Game.load(data, at_action: action_id, strict: true)
    end

    def depot_counts(game)
      game.depot.upcoming.group_by(&:name).transform_values(&:size)
    end

    def names(players)
      players.map(&:name)
    end

    it 'plays with Core privates, Nationalization removes trains and Allow resignation' do
      expect(game.optional_rules).to contain_exactly(:core_only, :nationalization_removes_trains, :allow_resignation)
    end

    it 'records the resignation request as a program_resign action, shown on the player card' do
      requested = load_at(resign_request_id)
      player = requested.player_by_id(7)

      expect(data['actions'].find { |action| action['id'] == resign_request_id }).to include('type' => 'program_resign',
                                                                                             'entity' => 7)
      expect(requested.resignation_requests).to eq(player => 2)
      expect(requested.resignation_status(player)).to eq('[Resigning at BR 2]')
      expect(requested.players.select(&:bankrupt)).to be_empty
    end

    describe 'resignation at the start of Bank Round 2' do
      let(:before) { load_at(resignation_id - 1) }
      let(:after) { load_at(resignation_id) }

      it 'eliminates the resigning player and nationalizes both of their Corps' do
        messages = after.log.map(&:message)

        expect(names(after.resigned_players)).to eq(['Player 1'])
        expect(after.resignation_requests).to be_empty
        expect(after.resignation_status(after.player_by_id(7))).to eq('[Resigned]')
        expect(messages).to include('ENR is nationalized at 64 L per share', 'DHR is nationalized at 64 L per share')
        expect(after.finished).to be(false)
      end

      it 'removes one 2+2 and one 3+1 per nationalized Corp, skipping the current 3T rank' do
        expect(depot_counts(before)).to include('3T' => 2, '2+2' => 3, '3+1' => 3)
        expect(depot_counts(after)).to eq(depot_counts(before).merge('2+2' => 1, '3+1' => 1))
      end
    end

    describe 'bankruptcy in Bank Round 3, in phase D' do
      let(:before) { load_at(first_bankruptcy_id - 1) }
      let(:after) { load_at(first_bankruptcy_id) }

      it 'starts with 2D+2 as the current rank and two trains in each following rank' do
        expect(depot_counts(before)).to eq('2D+2' => 2, '2+2W' => 2, '5T' => 2, '4E' => 2, '3D+3' => 20)
      end

      it 'removes a 2+2W and a 5T for JJR, then only a 4E for TSL, never the last train of a rank or an I train' do
        removals = after.log.map(&:message).grep(/is nationalized|removed from the depot/).last(5)

        expect(removals).to eq(['JJR is nationalized at 30 L per share',
                                'A 2+2W train is removed from the depot (1 left)',
                                'A 5T train is removed from the depot (1 left)',
                                'TSL is nationalized at 59 L per share',
                                'A 4E train is removed from the depot (1 left)'])
        expect(depot_counts(after)).to eq('2D+2' => 2, '2+2W' => 1, '5T' => 1, '4E' => 1, '3D+3' => 20)
      end

      it 'leaves two players in the game, which continues' do
        expect(names(after.remaining_players)).to contain_exactly('Player 2', 'Player 3')
        expect(after.finished).to be(false)
      end
    end

    describe 'last player standing' do
      it 'ends the game by bankruptcy when the second-to-last player is eliminated in Bank Round 4' do
        before = load_at(last_bankruptcy_id - 1)

        expect(before.finished).to be(false)
        expect(game.finished).to be(true)
        expect(game.game_end_reason).to eq(:bankrupt)
        expect(game.turn).to eq(4)
        expect(game.round).to be_a(Engine::Game::G1892CT::Round::Bank)
        expect(names(game.remaining_players)).to eq(['Player 2'])
      end

      it 'ranks the last player standing first, then the eliminated players, latest elimination first' do
        expect(game.result.keys).to eq([10, 9, 8, 7])
        expect(game.result.values.drop(1)).to eq([0, 0, 0])
      end
    end
  end
end

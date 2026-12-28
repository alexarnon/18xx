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

    describe 'Bank Round 4 after the second-to-last elimination' do
      let(:after_last_but_one) { load_at(last_bankruptcy_id) }
      let(:survivor_bankruptcy_id) { action_id_of('Player 2 is bankrupt and is eliminated') }
      let(:messages) { game.log.map(&:message) }

      it 'keeps collecting interest from the last player standing instead of ending the game' do
        survivor = after_last_but_one.player_by_id(10)

        expect(after_last_but_one.finished).to be(false)
        expect(names(after_last_but_one.remaining_players)).to eq(['Player 2'])
        expect(after_last_but_one.round.active_entities).to eq([survivor])
        expect(after_last_but_one.round.actions_for(survivor)).to include('choose', 'sell_shares')
        expect(after_last_but_one.log.last.message).to eq('Player 2 must raise 561 L by selling shares or taking loans')
      end

      it 'eliminates the last player standing when the emergency loan and share sale cannot cover the interest' do
        expect(survivor_bankruptcy_id).to be > last_bankruptcy_id
        expect(messages).to include('Player 2 takes 1 loan from the BIO and receives 100 L',
                                    'Player 2 sells a 10% share of ER and receives 69 L',
                                    'Player 2 pays 238 L of 630 L Open-Term interest to the BIO')
        expect(game.remaining_players).to be_empty
      end

      it 'pays the BIO dividend before the game ends by bankruptcy in Bank Round 4' do
        dividend = messages.index('BIO collected 383 L interest and pays a dividend of 190 L (19 L per share)')
        game_over = messages.index { |message| message.start_with?('-- Game over') }

        expect(dividend).to be > messages.index('-- Player 2 is bankrupt and is eliminated from the game --')
        expect(game_over).to be > dividend
        expect(messages.drop(game_over + 1)).to be_empty
        expect(game.finished).to be(true)
        expect(game.game_end_reason).to eq(:all_players_eliminated)
        expect(game.turn).to eq(4)
        expect(game.round).to be_a(Engine::Game::G1892CT::Round::Bank)
      end

      it 'ranks the eliminated players latest elimination first' do
        expect(game.result).to eq(10 => -100_000, 9 => -200_000, 8 => -300_000, 7 => -400_000)
        expect(game.result.keys).to eq([10, 9, 8, 7])
      end
    end
  end
end

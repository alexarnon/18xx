# frozen_string_literal: true

require 'spec_helper'

describe Engine::Game::G1892CT::Game do
  def load_fixture(name)
    JSON.parse(File.read("#{FIXTURES_DIR}/1892CT/#{name}.json"))
  end

  def load_at(action_id)
    Engine::Game.load(data, at_action: action_id, strict: true)
  end

  def bankrupt_action_ids
    data['actions'].select { |action| action['type'] == 'bankrupt' }.map { |action| action['id'] }
  end

  def depot_counts(game)
    game.depot.upcoming.group_by(&:name).transform_values(&:size)
  end

  def operating_corporations(game)
    game.corporations.select(&:floated?).reject { |corporation| corporation == game.bio }.map(&:name)
  end

  def round_log(game, heading)
    messages = game.log.map(&:message)
    start = messages.index(heading)
    finish = messages[(start + 1)..].index { |message| message.start_with?('-- ') && !message.include?('eliminated') }
    messages[start..(finish ? start + finish : -1)]
  end

  let(:game) { Engine::Game.load(data, strict: true) }
  let(:or_bankruptcy) { load_at(bankrupt_action_ids.first) }
  let(:before_or_bankruptcy) { load_at(bankrupt_action_ids.first - 1) }
  let(:depot_after_removals) { { '3+1' => 1, '2D+2' => 1, '2+2W' => 1, '5T' => 1, '4E' => 1 } }

  shared_examples 'an OR 2.1 bankruptcy of the president of three Corps' do |nationalized|
    it 'plays with Core privates, Nationalization removes trains and Allow resignation' do
      expect(game.optional_rules).to contain_exactly(:core_only, :nationalization_removes_trains, :allow_resignation)
    end

    it 'eliminates the president during OR 2.1, after the first 2+2 starts phase C' do
      expect(before_or_bankruptcy.round).to be_a(Engine::Round::Operating)
      expect(before_or_bankruptcy.round.round_num).to eq(1)
      expect(before_or_bankruptcy.turn).to eq(2)
      expect(before_or_bankruptcy.phase.name).to eq('C')
      expect(or_bankruptcy.players.select(&:bankrupt).map(&:name)).to eq(['Player 2'])
      expect(or_bankruptcy.finished).to be(false)
      expect(or_bankruptcy.game_ending_description).to be_nil
    end

    it 'nationalizes every Corp of the president and removes two depot trains for each' do
      messages = or_bankruptcy.log.map(&:message)

      nationalized.each { |name| expect(messages.grep(/^#{name} is nationalized at/).size).to eq(1) }
      expect(depot_counts(or_bankruptcy)).to include(depot_after_removals)
      expect(depot_counts(before_or_bankruptcy).values.sum - depot_counts(or_bankruptcy).values.sum).to eq(6)
      expect(before_or_bankruptcy.phase.name).to eq(or_bankruptcy.phase.name)
    end

    it 'starts the next turn only after the whole elimination' do
      messages = or_bankruptcy.log.map(&:message)
      elimination = messages.index('-- Player 2 is bankrupt and is eliminated from the game --')
      settled = messages.rindex { |message| message.start_with?('The angry BIO removes') }
      next_turn = messages[elimination..].index { |message| message.include?(' operates ') }

      expect(messages[elimination..settled].grep(/ operates /)).to be_empty
      expect(next_turn.nil? || elimination + next_turn > settled).to be(true)
    end
  end

  shared_examples 'a game ended after the BIO dividend of Bank Round 3' do |end_reason, description|
    it "ends with #{description} after the BIO dividend, with no repay sub-round" do
      messages = game.log.map(&:message)
      dividend = messages.rindex { |message| message.start_with?('BIO collected') }

      expect(game.finished).to be(true)
      expect(game.game_end_reason).to eq(end_reason)
      expect(game.game_ending_description).to eq(description)
      expect(game.turn).to eq(3)
      expect(game.round).to be_a(Engine::Game::G1892CT::Round::Bank)
      expect(messages[dividend..].last).to start_with('-- Game over')
      expect(messages[dividend..].grep(/repays/)).to be_empty
    end

    it 'applies the first resignation request and not the second once one player is left' do
      bank_round = round_log(game, '-- Bank Round 3 --')

      expect(bank_round[1]).to eq('-- Player 3 resigns and is eliminated from the game --')
      expect(bank_round.grep(/Player 1 resigns/)).to be_empty
      expect(game.resigned_players.map(&:name)).to eq(['Player 3'])
    end
  end

  describe 'fixture or_bankruptcy_later_operator' do
    let(:data) { load_fixture('or_bankruptcy_later_operator') }

    it_behaves_like 'an OR 2.1 bankruptcy of the president of three Corps', %w[DHR ER TSL]

    it 'goes on with the next Corp in OR 2.1' do
      expect(before_or_bankruptcy.round.entities.map(&:name)).to eq(%w[TSL ER ENR DHR JJR])
      expect(or_bankruptcy.round.round_num).to eq(1)
      expect(or_bankruptcy.current_entity.name).to eq('JJR')
      expect(operating_corporations(or_bankruptcy)).to contain_exactly('ENR', 'JJR')
    end

    it 'plays OR 2.2 with the surviving Corps' do
      operating = round_log(game, '-- Operating Round 2.2 (of 2) --')

      expect(operating).to include('Player 1 operates ENR', 'Player 3 operates JJR')
    end

    it_behaves_like 'a game ended after the BIO dividend of Bank Round 3', :all_players_eliminated, 'All players eliminated'

    it 'eliminates the last player on Bank Round 3 interest, leaving no player' do
      bank_round = round_log(game, '-- Bank Round 3 --')

      expect(bank_round).to include('-- Player 1 is bankrupt and is eliminated from the game --')
      expect(game.remaining_players).to be_empty
      expect(game.result).to eq(9 => -100_000, 8 => -200_000, 7 => -300_000)
    end
  end

  describe 'fixture or_bankruptcy_last_operator' do
    let(:data) { load_fixture('or_bankruptcy_last_operator') }

    it_behaves_like 'an OR 2.1 bankruptcy of the president of three Corps', %w[DHR ER TSL]

    it 'ends OR 2.1 when its last Corp is nationalized and starts OR 2.2' do
      expect(before_or_bankruptcy.round.entities.map(&:name)).to eq(%w[TSL ER ENR JJR DHR])
      expect(or_bankruptcy.round).to be_a(Engine::Round::Operating)
      expect(or_bankruptcy.round.round_num).to eq(2)
      expect(or_bankruptcy.current_entity.name).to eq('ENR')
      expect(operating_corporations(or_bankruptcy)).to contain_exactly('ENR', 'JJR')
    end

    it_behaves_like 'a game ended after the BIO dividend of Bank Round 3', :last_player_standing, 'Last player standing'

    it 'keeps the last player in the game after paying the Bank Round 3 interest' do
      bank_round = round_log(game, '-- Bank Round 3 --')

      expect(bank_round).to include('Player 1 pays 357 L interest to the BIO')
      expect(game.remaining_players.map(&:name)).to eq(['Player 1'])
      expect(game.result).to eq(9 => -808, 8 => -200_000, 7 => -300_000)
    end
  end

  describe 'fixture or_bankruptcy_all_corporations' do
    let(:data) { load_fixture('or_bankruptcy_all_corporations') }

    it_behaves_like 'an OR 2.1 bankruptcy of the president of three Corps', %w[ENR DHR JJR TSL]

    it 'pays the other holders for their shares of the nationalized Corps' do
      messages = or_bankruptcy.log.map(&:message)

      expect(messages).to include('Player 3 receives 50 L for 1 share of JJR', 'Player 1 receives 50 L for 1 share of JJR')
    end

    it 'leaves no public Corp and skips OR 2.2' do
      messages = or_bankruptcy.log.map(&:message)

      expect(operating_corporations(or_bankruptcy)).to be_empty
      expect(messages).to include('No public corporations => Operating Round 2.2 (of 2) is skipped', '-- Bank Round 2 --')
      expect(or_bankruptcy.round).to be_a(Engine::Game::G1892CT::Round::Bank)
    end

    it 'goes on to Game Round 3 with two players and skips both of its ORs' do
      messages = game.log.map(&:message)

      expect(messages).to include('No public corporations => Operating Round 3.1 (of 2) is skipped',
                                  'No public corporations => Operating Round 3.2 (of 2) is skipped')
    end

    it_behaves_like 'a game ended after the BIO dividend of Bank Round 3', :last_player_standing, 'Last player standing'

    it 'ranks the last player first with a positive value' do
      expect(game.remaining_players.map(&:name)).to eq(['Player 1'])
      expect(game.result).to eq(9 => 14, 8 => -200_000, 7 => -300_000)
    end
  end
end

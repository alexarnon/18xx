# frozen_string_literal: true

require 'spec_helper'
require_relative 'helpers'

describe Engine::Game::G1892CT::Game do
  include G1892CTSpecHelpers

  let(:players) { %w[a b c] }
  let(:optional_rules) { [:allow_resignation] }
  let(:game) { described_class.new(players, seed: 1, optional_rules: optional_rules) }
  let(:bank_round) { Engine::Game::G1892CT::Round::Bank }
  let(:loan_round) { Engine::Game::G1892CT::Round::Loan }

  def resign(name, cancel: false)
    game.process_action(Engine::Action::ProgramResign.new(player(name), cancel: cancel))
  end

  def resign!(name, cancel: false)
    process!(Engine::Action::ProgramResign.new(player(name), cancel: cancel))
  end

  def pass_until_turn(turn)
    pass_turn until game.finished || (game.round.is_a?(loan_round) && game.turn == turn)
  end

  def card_status(name)
    game.player_card_extra_rows(player(name))[2..]
  end

  describe 'without the optional rule' do
    let(:optional_rules) { [] }

    it 'does not offer resignation as a programmed action' do
      expect(game.available_programmed_actions).not_to include(Engine::Action::ProgramResign)
      expect(game.resignation_description(player('a'))).to be_nil
    end

    it 'rejects a resignation request' do
      resign('a')

      expect(game.exception).to be_a(Engine::GameError)
      expect(game.resignation_requested?(player('a'))).to be(false)
    end
  end

  describe 'requesting' do
    it 'offers resignation as a programmed action alongside the default ones' do
      expect(game.available_programmed_actions).to eq(
        [Engine::Action::ProgramBuyShares, Engine::Action::ProgramSharePass, Engine::Action::ProgramResign]
      )
    end

    it 'is accepted out of turn, logged publicly and shown on the player card' do
      expect(game.current_entity).not_to eq(player('b'))

      resign!('b')

      expect(messages.last).to eq('b will resign at the start of Bank Round 1')
      expect(card_status('b')).to eq([['[Resigning at BR 1]', '']])
      expect(card_status('a')).to eq([])
      expect(game.resignation_description(player('b'))).to eq('You will resign at the start of Bank Round 1.')
    end

    it 'does not store the request among the programmed actions' do
      resign!('a')

      expect(game.programmed_actions[player('a')]).to be_empty
    end

    it 'rejects a second request from the same player' do
      resign!('a')
      resign('a')

      expect(game.exception).to be_a(Engine::GameError)
    end

    it 'can be cancelled before it takes effect' do
      resign!('a')
      resign!('a', cancel: true)

      expect(messages.last).to eq('a cancels the resignation request')
      expect(card_status('a')).to eq([])

      pass_until_turn(2)

      expect(player('a').bankrupt).to be_falsey
      expect(messages).not_to include(a_string_including('resigns'))
    end

    it 'replays the request and its cancellation from the action list' do
      resign!('a')
      resign!('b')
      resign!('a', cancel: true)

      replayed = described_class.new(players, seed: 1, optional_rules: optional_rules, actions: game.actions.map(&:to_h))

      expect(replayed.exception).to be_nil
      expect(replayed.resignation_requests.transform_keys(&:name)).to eq('b' => 1)
    end

    it 'rejects a cancellation without a request' do
      resign('a', cancel: true)

      expect(game.exception).to be_a(Engine::GameError)
    end

    it 'is rejected from an eliminated player' do
      game.eliminate_player!(player('a'))
      resign('a')

      expect(game.exception).to be_a(Engine::GameError)
    end
  end

  describe 'taking effect' do
    it 'eliminates the player at the start of the next Bank Round, before interest is collected' do
      take_loans_until_stock_round('a' => 2)
      resign!('a')

      pass_until_turn(2)

      start = messages.index('-- Bank Round 1 --')
      expect(messages[start + 1]).to eq('-- a resigns and is eliminated from the game --')
      expect(messages[start..].grep(/\Aa pays/)).to eq(['a pays 14 L of 14 L Open-Term interest to the BIO'])
      expect(messages[start..]).to include('BIO collected 14 L interest and pays a dividend of 0 L (0 L per share)')
      expect(player('a').bankrupt).to be(true)
      expect(player('a').loans).to be_empty
      expect(player('a').cash).to eq(0)
      expect(card_status('a')).to eq([['[Resigned]', '']])
      expect(game.resignation_description(player('a'))).to eq('You have resigned from the game.')
      expect(game.eliminated_players).to eq([player('a')])
    end

    it 'eliminates several players in player order' do
      players << 'd'
      resign!('c')
      resign!('a')

      pass_until_turn(2)

      expect(messages.grep(/resigns and is eliminated/)).to eq([
        '-- a resigns and is eliminated from the game --',
        '-- c resigns and is eliminated from the game --',
      ])
      expect(game.finished).to be(false)
    end

    it 'ends the game after the BIO dividend of the Bank Round when one player is left' do
      take_loans_until_stock_round('c' => 2)
      resign!('a')
      resign!('b')
      resign!('c')

      pass_until_turn(2)

      start = messages.index('-- Bank Round 1 --')
      dividend = messages.index { |message| message.start_with?('BIO collected') }
      expect(game.finished).to be(true)
      expect(game.game_end_reason).to eq(:last_player_standing)
      expect(game.round).to be_a(bank_round)
      expect(messages.grep(/resigns and is eliminated/).size).to eq(2)
      expect(messages[start..]).to include('c pays 14 L interest to the BIO')
      expect(dividend).to be > start
      expect(messages.index { |message| message.start_with?('-- Game over') }).to be > dividend
      expect(player('c').bankrupt).to be_falsey
      expect(game.result.keys.first).to eq(player('c').id)
    end

    it 'applies a request made during a Bank Round to the next Bank Round' do
      take_loans_until_stock_round('a' => 2, 'b' => 2)
      pass_turn until game.round.is_a?(bank_round)

      resign!('b')

      expect(card_status('b')).to eq([['[Resigning at BR 2]', '']])
      pass_until_turn(2)
      expect(player('b').bankrupt).to be_falsey

      pass_until_turn(3)
      expect(player('b').bankrupt).to be(true)
      expect(messages).to include('-- b resigns and is eliminated from the game --')
    end

    it 'drops the request when the player goes bankrupt first' do
      resign!('a')
      game.eliminate_player!(player('a'))

      expect(game.resignation_requested?(player('a'))).to be(false)
      expect(card_status('a')).to eq([])
      expect(game.resigned_players).to be_empty
    end
  end

  describe 'once the game end is triggered' do
    def trigger_game_end
      game.phase.next! until game.phase.current == game.phase.phases.last
    end

    it 'voids pending requests and logs it' do
      resign!('a')

      trigger_game_end

      expect(messages).to include("a's resignation request is void: the game end has been triggered")
      expect(game.resignation_requested?(player('a'))).to be(false)
      expect(card_status('a')).to eq([])
    end

    it 'rejects new requests' do
      trigger_game_end
      resign('a')

      expect(game.exception).to be_a(Engine::GameError)
      expect(game.can_request_resignation?(player('a'))).to be(false)
      expect(game.resignation_description(player('a'))).to eq('Resignation is closed: the game end has been triggered.')
    end
  end
end

describe Engine::Step::Program do
  it 'rejects a resignation request in a title without resignation' do
    game = Engine::Game::G1889::Game.new(%w[a b c], seed: 1)
    game.process_action(Engine::Action::ProgramResign.new(game.players.first))

    expect(game.exception).to be_a(Engine::GameError)
    expect(game.exception.message).to eq('Resignation is not available in this game')
  end
end

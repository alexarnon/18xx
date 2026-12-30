# frozen_string_literal: true

require 'view/game/actionable'
require 'view/game/emergency_money'
require 'view/game/titles/g_1892_ct/loan_round'

module View
  module Game
    module G1892CT
      class BankRound < LoanRound
        include Actionable
        include EmergencyMoney

        EMERGENCY_ACTIONS = %w[sell_shares bankrupt].freeze

        def render
          step = @game.round.active_step
          player = step&.current_entity
          actions = (player && @game.round.actions_for(player)) || []

          children = []
          prime_rate_status = @game.prime_rate_status
          children << h('div.margined', { style: { fontWeight: 'bold' } }, prime_rate_status) if prime_rate_status
          children << h('div.margined', step.player_status(player)) if player
          children << h(Choose) if actions.include?('choose')
          children.concat(render_emergency_money_raising(player)) if actions.intersect?(EMERGENCY_ACTIONS)
          children << h(Players, game: @game)
          children << render_banks

          h(:div, { style: { marginTop: '1rem' } }, children)
        end
      end
    end
  end
end

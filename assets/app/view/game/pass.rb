# frozen_string_literal: true

require 'view/game/pass_button'
require 'view/game/pass_auto_button'

module View
  module Game
    class Pass < Snabberb::Component
      include Actionable

      needs :actions, default: []

      def render
        children = []
        if @actions.include?('pass')
          step = @game.round.active_step
          return h(View::Game.const_get(step.pass_controls_view)) if step.respond_to?(:pass_controls_view)

          children << h(PassButton)
          children << h(PassAutoButton) if @game.round.show_auto? && @game.active_players_id.include?(@user&.dig('id'))
        end
        h(:div, children.compact)
      end
    end
  end
end

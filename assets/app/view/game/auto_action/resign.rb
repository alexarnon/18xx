# frozen_string_literal: true

require 'view/game/auto_action/base'

module View
  module Game
    module AutoAction
      class Resign < Base
        def render
          requested = @game.resignation_requested?(@sender)
          children = [h(:h3, "Resign#{' (Requested)' if requested}")]
          if (description = @game.resignation_description(@sender))
            children << h(:p, description)
          end
          children << h(:div, [render_toggle(requested)]) if requested || @game.can_request_resignation?(@sender)
          children
        end

        def render_toggle(requested)
          return render_button('Cancel resignation') { resign(cancel: true) } if requested

          render_button('Request resignation') { resign(cancel: false) }
        end

        def resign(cancel:)
          process_action(Engine::Action::ProgramResign.new(@sender, cancel: cancel))
        end
      end
    end
  end
end

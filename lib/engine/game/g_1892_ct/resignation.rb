# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module Resignation
        def available_programmed_actions
          allow_resignation? ? super + [Engine::Action::ProgramResign] : super
        end

        def resignation_requests
          @resignation_requests ||= {}
        end

        def resigned_players
          @resigned_players ||= []
        end

        def resignation_requested?(player)
          resignation_requests.include?(player)
        end

        def can_request_resignation?(player)
          allow_resignation? && !player.bankrupt && !resignation_requested?(player) && !game_end_check_final_phase?
        end

        def resignation_bank_round
          @round.is_a?(G1892CT::Round::Bank) ? @turn + 1 : @turn
        end

        def program_resignation!(player, cancel: false)
          cancel ? cancel_resignation!(player) : request_resignation!(player)
        end

        def request_resignation!(player)
          raise GameError, "#{player.name} cannot request resignation" unless can_request_resignation?(player)

          resignation_requests[player] = resignation_bank_round
          @log << "#{player.name} will resign at the start of Bank Round #{resignation_requests[player]}"
        end

        def cancel_resignation!(player)
          raise GameError, "#{player.name} has not requested resignation" unless resignation_requested?(player)

          resignation_requests.delete(player)
          @log << "#{player.name} cancels the resignation request"
        end

        def resign_requested_players!
          @players.select { |player| resignation_requests[player] == @turn }.each do |player|
            break if @finished

            eliminate_player!(player, resigned: true)
            end_game!(:bankrupt) if bankruptcy_limit_reached?
          end
        end

        def void_resignation_requests!
          resignation_requests.each_key do |player|
            @log << "#{player.name}'s resignation request is void: the game end has been triggered"
          end
          resignation_requests.clear
        end

        def resignation_status(player)
          return '[Resigned]' if resigned_players.include?(player)

          "[Resigning at BR #{resignation_requests[player]}]" if resignation_requested?(player)
        end

        def resignation_description(player)
          return unless allow_resignation?
          return 'You have resigned from the game.' if resigned_players.include?(player)
          return 'You are eliminated from the game.' if player.bankrupt
          return "You will resign at the start of Bank Round #{resignation_requests[player]}." if resignation_requested?(player)
          return 'Resignation is closed: the game end has been triggered.' if game_end_check_final_phase?

          "Resign at the start of Bank Round #{resignation_bank_round}, before interest is collected. "\
            'Your Corps are nationalized, your other shares go to the Bank Pool at market value, '\
            'and your loans are settled from your cash. The request is public and can be cancelled until then.'
        end
      end
    end
  end
end

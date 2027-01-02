# frozen_string_literal: true

require 'view/game/pass_button'
require 'view/game/titles/g_1892_ct/multi_bid_draft'

module View
  module Game
    module G1892CT
      class MultiBidControls < Snabberb::Component
        include Actionable
        include MultiBidDraft

        def render
          bids = draft_bids.values
          player = @game.current_entity
          primary = if bids.empty?
                      h(PassButton)
                    else
                      submit = -> { process_action(Engine::Action::SubmitBids.new(player, bids: bids)) }
                      h(:button, { on: { click: submit } }, 'Submit Bids')
                    end

          buttons = [h(:div, [primary])]
          unless bids.empty?
            reset = -> { store(:auction_bid_draft, nil) }
            buttons << h(:button, { on: { click: reset } }, 'Reset Bids')
          end

          total = @game.committed_cash(player) + bids.sum(&:price)
          grid = { display: 'grid', gridTemplateColumns: '8rem max-content', justifyContent: 'start' }
          h(:div, [
            h(:div, { style: grid }, buttons),
            h(:div, "Total commitments: #{@game.format_currency(total)} of #{@game.format_currency(player.cash)}"),
          ])
        end
      end
    end
  end
end

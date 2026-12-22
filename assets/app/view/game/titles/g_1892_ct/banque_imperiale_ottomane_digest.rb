# frozen_string_literal: true

require 'view/game/titles/g_1892_ct/banque_imperiale_ottomane'

module View
  module Game
    module G1892CT
      class BanqueImperialeOttomaneDigest < BanqueImperialeOttomane
        def card_children
          children = [render_title]
          children << render_last_dividend if @game.bio_last_dividend
          children << render_projected_interest
          children.concat([render_treasury, render_loan_digest])
        end

        def render_treasury
          h('table.center', table_props, [
            h(:tbody, [
              h('tr.ipo', [
                h('td.left', @game.ipo_name(@corporation)),
                h('td.right', { style: { paddingRight: '1.3rem' } }, share_number_str(@corporation.num_ipo_shares)),
                h('td.padded_number', share_price_str(@corporation.par_price)),
              ]),
            ]),
          ])
        end

        def render_loan_digest
          current_color = @game.phase.tiles.last
          h(:div, [
            h('table.center', table_props, [h(:tbody, render_loan_status_rows)]),
            h('table.center', table_props, [
              h(:thead, [h(:tr, [h(:th, 'Phase'), h(:th, 'Max Loans')])]),
              h(:tbody, [render_phase_loan_limit_row(current_color, @game.voluntary_loan_limit, true)]),
            ]),
          ])
        end
      end
    end
  end
end

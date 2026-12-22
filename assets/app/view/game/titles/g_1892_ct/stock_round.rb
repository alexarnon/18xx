# frozen_string_literal: true

require 'view/game/titles/g_1892_ct/auction_slots'
require 'view/game/titles/g_1892_ct/banque_imperiale_ottomane_digest'
require 'view/game/round/stock'

module View
  module Game
    module G1892CT
      class StockRound < View::Game::Round::Stock
        def render_bank
          h(:div, [super, render_bio])
        end

        def render_corporations
          [h(AuctionSlots), *super, render_bio_digest]
        end

        def render_bio_digest
          bio = @game.bio
          input = render_input(bio)
          children = [h(BanqueImperialeOttomaneDigest, corporation: bio)]
          children << input if input && @selected_corporation == bio
          h(:div, { style: { display: 'inline-block', verticalAlign: 'top' } }, children)
        end

        def render_bio
          h(:div, { style: { display: 'inline-block', verticalAlign: 'top', marginBottom: '1rem' } }, [
            h(Corporation, corporation: @game.bio, selectable: false),
          ])
        end
      end
    end
  end
end

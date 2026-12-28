# frozen_string_literal: true

require_relative '../../../step/auctioner'
require_relative 'item_bidding'

module Engine
  module Game
    module G1892CT
      module Step
        module ItemAuction
          include Engine::Step::Auctioner
          include ItemBidding

          def available
            []
          end

          def auctioning; end
        end
      end
    end
  end
end

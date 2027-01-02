# frozen_string_literal: true

require_relative 'bid'

module Engine
  module Action
    class SubmitBids < Base
      attr_reader :bids

      def initialize(entity, bids:)
        super(entity)
        @bids = bids
      end

      def self.h_to_args(h, game)
        entity = game.get(h['entity_type'], h['entity'])
        { bids: h.fetch('bids').map { |bid| Bid.new(entity, **Bid.h_to_args(bid, game)) } }
      end

      def args_to_h
        { 'bids' => @bids.map(&:args_to_h) }
      end
    end
  end
end

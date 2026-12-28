# frozen_string_literal: true

require_relative 'base'

module Engine
  module Action
    class ProgramResign < Base
      attr_reader :cancel

      def initialize(entity, cancel: false)
        super(entity)
        @cancel = cancel
      end

      def self.h_to_args(h, _game)
        { cancel: h['cancel'] }
      end

      def args_to_h
        { 'cancel' => @cancel }
      end
    end
  end
end

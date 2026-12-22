# frozen_string_literal: true

require_relative '../../../step/base'

module Engine
  module Game
    module G1892CT
      module Step
        class TakeLoans < Engine::Step::Base
          def setup
            @consecutive_passes = 0
            @game.open_short_term_loan_slots!
          end

          def description
            'Take Loans'
          end

          def pass_description
            'Pass (Loans)'
          end

          def actions(entity)
            return [] unless entity == current_entity
            return %w[pass] unless can_act?(entity)

            %w[choose pass]
          end

          def can_act?(entity)
            can_take_loans?(entity) || can_bid_short_term_loans?(entity)
          end

          def can_take_loans?(entity)
            @game.can_take_regular_loans?(entity) && @game.max_loans_per_turn(entity).positive?
          end

          def can_bid_short_term_loans?(entity)
            @game.can_bid_short_term_loans?(entity)
          end

          def can_bid_short_term_loan_slot?(entity, slot)
            can_bid_short_term_loans?(entity) && slot.bidder != entity
          end

          def auto_actions(entity)
            return if entity != current_entity || can_act?(entity)

            [Engine::Action::Pass.new(entity)]
          end

          def choice_name
            'Take loans'
          end

          def choices
            return {} unless can_take_loans?(current_entity)

            counts = (1..@game.max_loans_per_turn(current_entity)).to_a
            counts.to_h { |count| [count.to_s, "#{count} Loan#{count == 1 ? '' : 's'}"] }
          end

          def choice_explanation
            return if priority_deal_moving? || current_entity != @round.entities.first

            ['Warning: you hold the Priority Deal. Taking a loan starts moving it, as in a Stock Round, to the left of '\
             'the last player to take a loan.']
          end

          def priority_deal_moving?
            !!@round.last_to_act
          end

          def process_choose(action)
            if action.choice.is_a?(Hash)
              process_short_term_loan_bid(action.entity, action.choice)
            else
              process_take_loans(action.entity, action.choice)
            end
            @round.last_to_act = action.entity if priority_deal_moving? || action.entity == @round.entities.first
            @consecutive_passes = 0
            @round.next_entity_index!
          end

          def process_take_loans(player, choice)
            count = choice.to_i
            raise GameError, "#{player.name} cannot take #{choice} loans" unless choices.include?(count.to_s)

            @game.take_loans!(player, count)
          end

          def process_short_term_loan_bid(player, choice)
            slot = @game.short_term_loan_slots[choice['slot'].to_i]
            price = choice['price'].to_i
            raise GameError, 'No such Short-Term Loan' unless slot
            raise GameError, "#{player.name} may not take Short-Term Loans" unless can_bid_short_term_loans?(player)
            raise GameError, "#{player.name} already has the high bid on this Short-Term Loan" if slot.bidder == player

            min = @game.min_short_term_loan_bid(slot)
            raise GameError, "Bid must be at least #{@game.format_currency(min)}" if price < min
            unless @game.valid_bid_amount?(price)
              raise GameError, "Bids must be multiples of #{@game.format_currency(@game.bid_multiple)}"
            end

            @game.bid_short_term_loan!(player, slot, price)
          end

          def process_pass(action)
            player = action.entity
            if can_act?(player)
              log_pass(player)
            else
              @log << "#{player.name} is unable to take loans and passes"
            end
            @consecutive_passes += 1
            @round.next_entity_index!
            return unless @consecutive_passes == @round.entities.size

            @game.award_short_term_loans!
            pass!
          end
        end
      end
    end
  end
end

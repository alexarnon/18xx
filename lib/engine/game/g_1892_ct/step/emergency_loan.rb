# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module Step
        module EmergencyLoan
          def choice_name
            'Emergency loan'
          end

          def choices
            { 'loan' => "Take a loan (#{@game.format_currency(@game.loan_value)})" }
          end

          def process_choose(action)
            borrower = loan_borrower(action.entity)
            raise GameError, "#{borrower.name} cannot take a loan" unless can_take_emergency_loan?(action.entity)

            @game.take_loans!(borrower, 1)
          end
        end
      end
    end
  end
end

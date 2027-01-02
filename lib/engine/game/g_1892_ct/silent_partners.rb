# frozen_string_literal: true

module Engine
  module Game
    module G1892CT
      module SilentPartners
        SILENT_PARTNERS_RULE = :silent_partners
        SILENT_PARTNER_MINIMUM_PERCENT = 150
        SILENT_PARTNER_SCORE_PERCENT = 10

        def silent_partners?
          @optional_rules.include?(self.class::SILENT_PARTNERS_RULE)
        end

        def company_sellable?(company)
          super && !company.meta[:silent_partner_advance]
        end

        def fund_silent_partner!(player, company)
          advance = company.meta[:silent_partner_advance]
          return unless advance

          @bank.spend(advance, player)
          @log << "#{player.name} receives #{format_currency(advance)} from #{company.name}"
        end

        def expire_unsold_silent_partners!
          @companies.each do |company|
            cutoff = company.meta[:silent_partner_cutoff]
            next if !cutoff || company.owner != @bank || !phase_color_available?(cutoff)

            company.close!
            @log << "#{company.name} closes unsold"
          end
        end

        def silent_partner_deduction(player, score)
          score_share = (score * self.class::SILENT_PARTNER_SCORE_PERCENT / 100.0).floor
          player.companies.sum do |company|
            advance = company.meta[:silent_partner_advance]
            next 0 unless advance

            minimum = (advance * self.class::SILENT_PARTNER_MINIMUM_PERCENT / 100.0).floor
            [minimum, score_share].max
          end
        end
      end
    end
  end
end

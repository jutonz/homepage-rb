# typed: strict

module Recipes
  class FractionParser
    Fraction = T.type_alias { [T.nilable(Integer), T.nilable(Integer)] }

    sig {
      params(input: T.nilable(T.any(String, Numeric)))
        .returns(Fraction)
    }
    def self.parse(input)
      return [nil, nil] if input.blank?

      input = input.to_s.strip

      # Handle whole numbers
      if /^\d+$/.match?(input)
        return [input.to_i, 1]
      end

      # Handle decimals
      if /^\d*\.\d+$/.match?(input)
        return parse_decimal(input.to_f)
      end

      # Handle mixed numbers (e.g., "2 1/2")
      if (match = /^(?<whole>\d+)\s+(?<num>\d+)\/(?<denom>\d+)$/.match(input))
        whole = match[:whole].to_i
        num = match[:num].to_i
        denom = match[:denom].to_i
        return [whole * denom + num, denom]
      end

      # Handle simple fractions (e.g., "1/2")
      if (match = /^(?<num>\d+)\/(?<denom>\d+)$/.match(input))
        num = match[:num].to_i
        denom = match[:denom].to_i
        return [num, denom] if denom != 0
      end

      # Invalid format
      [nil, nil]
    end

    sig { params(decimal: Float).returns([Integer, Integer]) }
    private_class_method def self.parse_decimal(decimal)
      return [decimal.to_i, 1] if # mutineer:disable-line -- guard overlap
        (decimal % 1).zero? # mutineer:disable-line -- guard overlap

      # Convert decimal to fraction using continued fractions
      tolerance = 1e-10
      max_denominator = 10000

      # Find the best rational approximation
      num, denom = rationalize(decimal, tolerance, max_denominator)
      [num, denom]
    end

    sig {
      params(decimal: Float, tolerance: Float, max_denominator: Integer)
        .returns([Integer, Integer])
    }
    private_class_method def self.rationalize(
      decimal,
      tolerance,
      max_denominator
    )
      return [decimal.to_i, 1] if # mutineer:disable-line -- guard overlap
        (decimal % 1).zero? # mutineer:disable-line -- guard overlap

      # Use the continued fraction algorithm
      original = decimal
      a = decimal.floor
      remainder = decimal - a

      if remainder < tolerance
        return [a, 1]
      end

      # Start with convergents
      h_prev2, h_prev1 = 0, 1
      k_prev2, k_prev1 = 1, 0

      loop do
        remainder = 1.0 / remainder
        a = remainder.floor
        remainder -= a

        h_curr = a * h_prev1 + h_prev2
        k_curr = a * k_prev1 + k_prev2

        break if k_curr > max_denominator

        # Check if we have a good enough approximation
        if (original - h_curr.to_f / k_curr).abs < tolerance
          return [h_curr, k_curr]
        end

        break if remainder < tolerance

        h_prev2, h_prev1 = h_prev1, h_curr
        k_prev2, k_prev1 = k_prev1, k_curr
      end

      # Fallback for common decimals
      case decimal.to_d
      when BigDecimal("0.25") then [1, 4]
      when BigDecimal("0.5") then [1, 2]
      when BigDecimal("0.75") then [3, 4]
      when BigDecimal("0.33"), BigDecimal("0.333"), BigDecimal("0.3333") then [1, 3]
      when BigDecimal("0.67"), BigDecimal("0.667"), BigDecimal("0.6667") then [2, 3]
      else
        # Default approximation
        denominator = 100
        numerator = (decimal * denominator).round
        gcd = numerator.gcd(denominator)
        [numerator / gcd, denominator / gcd]
      end
    end
  end
end

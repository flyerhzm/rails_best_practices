# frozen_string_literal: true

require 'prism'

module RailsBestPractices
  module InlineDisables
    # Collects comments with their locations for inline disable directives.
    class CommentParser
      attr_reader :comments

      def initialize(content)
        @content = content
      end

      def comments
        @comments ||= Prism.parse(@content).comments.map do |comment|
          [:@comment, comment.slice, [comment.location.start_line, comment.location.start_column]]
        end
      end
    end
  end
end

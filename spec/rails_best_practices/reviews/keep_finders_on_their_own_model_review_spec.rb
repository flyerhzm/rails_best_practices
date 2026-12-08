# frozen_string_literal: true

require 'spec_helper'

module RailsBestPractices
  module Reviews
    describe KeepFindersOnTheirOwnModelReview do
      let(:runner) { Core::Runner.new(reviews: described_class.new) }

      it 'keeps finders on thier own model' do
        content = <<-EOF
        class Post < ActiveRecord::Base
          has_many :comments

          def find_valid_comments
            self.comment.find(:all, conditions: { is_spam: false },
                                    limit: 10)
          end
        end
        EOF
        runner.review('app/models/post.rb', content)
        expect(runner.errors.size).to eq(1)
        expect(runner.errors[0].to_s).to eq('app/models/post.rb:5 - keep finders on their own model')
      end

      it 'keeps finders on thier own model with all method' do
        content = <<-EOF
        class Post < ActiveRecord::Base
          has_many :comments

          def find_valid_comments
            self.comment.all(conditions: { is_spam: false },
                             limit: 10)
          end
        end
        EOF
        runner.review('app/models/post.rb', content)
        expect(runner.errors.size).to eq(1)
        expect(runner.errors[0].to_s).to eq('app/models/post.rb:5 - keep finders on their own model')
      end

      it 'does not keep finders on thier own model with self finder' do
        content = <<-EOF
        class Post < ActiveRecord::Base
          has_many :comments

          def find_valid_comments
            self.find(:all, conditions: { is_spam: false },
                                    limit: 10)
          end
        end
        EOF
        runner.review('app/models/post.rb', content)
        expect(runner.errors.size).to eq(0)
      end

      it 'does not keep finders on thier own model with own finder' do
        content = <<-EOF
        class Post < ActiveRecord::Base
          has_many :comments

          def find_valid_comments
            Post.find(:all, conditions: { is_spam: false },
                                    limit: 10)
          end
        end
        EOF
        runner.review('app/models/post.rb', content)
        expect(runner.errors.size).to eq(0)
      end

      it 'does not keep finders on their own model without finder' do
        content = <<-EOF
        class Post < ActiveRecord::Base
          has_many :comments

          def find_valid_comments
            self.comments.destroy_all
          end
        end
        EOF
        runner.review('app/models/post.rb', content)
        expect(runner.errors.size).to eq(0)
      end

      it 'does not keep finders on their own model with ruby Array#find' do
        content = <<-EOF
        class Post < ActiveRecord::Base
          has_many :comments

          def active_comments
            self.comments.find {|comment| comment.status == 'active'}
          end
        end
        EOF
        runner.review('app/models/post.rb', content)
        expect(runner.errors.size).to eq(0)
      end

      it 'does not raise for a finder call without receiver' do
        content = <<-EOF
        class Post < ActiveRecord::Base
          def all_active
            find(:all, conditions: { is_spam: false })
          end
        end
        EOF
        runner.review('app/models/post.rb', content)
        expect(runner.errors.size).to eq(0)
      end

      it 'does not check ignored files' do
        runner = Core::Runner.new(reviews: described_class.new(ignored_files: %r{app/models/post\.rb}))
        content = <<-EOF
        class Post < ActiveRecord::Base
          has_many :comments

          def find_valid_comments
            self.comment.find(:all, conditions: { is_spam: false },
                                    limit: 10)
          end
        end
        EOF
        runner.review('app/models/post.rb', content)
        expect(runner.errors.size).to eq(0)
      end
    end
  end
end

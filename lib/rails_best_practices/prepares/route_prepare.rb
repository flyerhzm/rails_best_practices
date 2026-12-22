# frozen_string_literal: true

module RailsBestPractices
  module Prepares
    # Remembber routes.
    class RoutePrepare < Core::Check
      interesting_nodes :command, :command_call, :method_add_block, :do_block, :brace_block
      interesting_files ROUTE_FILES

      RESOURCES_ACTIONS = %w[index show new create edit update destroy].freeze
      RESOURCE_ACTIONS = %w[show new create edit update destroy].freeze

      def initialize
        @routes = Prepares.routes
        @namespaces = []
        @controller_names = []
      end

      # remember route for rails3.
      add_callback :start_command do |node|
        case node.message.to_s
        when 'resources'
          add_resources_routes(node)
        when 'resource'
          add_resource_routes(node)
        when 'get', 'post', 'put', 'patch', 'delete'
          first_argument = node.arguments.all.first
          second_argument = node.arguments.all[1]
          if @controller_names.last
            if first_argument.node_type == :bare_assoc_hash
              action_names = [static_route_value(first_argument.hash_values.first)].compact
            elsif first_argument.node_type == :array
              action_names = first_argument.array_values.map { |action_node| static_route_value(action_node) }.compact
            elsif second_argument.try(:node_type) == :bare_assoc_hash && second_argument.hash_value('to').present?
              if second_argument.hash_value('to').node_type == :string_literal
                route_value = static_route_value(second_argument.hash_value('to'))
                action_names = route_value ? [route_value.split('#')[1]].compact : []
              else
                action_names = [static_route_value(second_argument.hash_value('to'))].compact
              end
            elsif first_argument.node_type == :symbol_literal && second_argument.try(:node_type) &&
                  second_argument.node_type == :symbol_literal
              action_names =
                node.arguments.all.select { |arg| arg.node_type == :symbol_literal }
                    .map { |arg| static_route_value(arg) }.compact
            else
              action_names = [static_route_value(first_argument)].compact
            end
            action_names.each do |action_name|
              @routes.add_route(current_namespaces, current_controller_name, action_name)
            end
          else
            if first_argument.node_type == :bare_assoc_hash
              route_node = first_argument.hash_values.first
              # do not parse redirect block
              if route_node.node_type != :method_add_arg
                route_value = static_route_value(route_node)
                if route_value
                  controller_name, action_name = route_value.split('#')
                  if controller_name.present?
                    @routes.add_route(current_namespaces, controller_name.underscore, action_name)
                  end
                end
              end
            elsif first_argument.node_type == :array
              first_argument.array_values.each do |action_node|
                action_name = static_route_value(action_node)
                @routes.add_route(current_namespaces, controller_name, action_name) if action_name
              end
            elsif second_argument.try(:node_type) == :bare_assoc_hash
              if second_argument.hash_value('to').present?
                route_value = static_route_value(second_argument.hash_value('to'))
                if route_value
                  controller_name, action_name = route_value.split('#')
                  @routes.add_route(current_namespaces, controller_name.try(:underscore), action_name)
                end
              else
                controller_name = current_controller_name
                action_name = static_route_value(second_argument.hash_value('action'))
                @routes.add_route(current_namespaces, controller_name.try(:underscore), action_name) if action_name
              end
            else
              route_value = static_route_value(first_argument)
              if route_value
                controller_name, action_name = route_value.split('/')
                @routes.add_route(current_namespaces, controller_name.try(:underscore), action_name)
              end
            end
          end
        when 'match'
          options = node.arguments.all.last
          case options.node_type
          when :bare_assoc_hash
            if options.hash_value('controller').present?
              controller_node = options.hash_value('controller')
              next if controller_node.node_type == :regexp_literal

              controller_name = static_route_value(controller_node)
              if controller_name
                action_node = options.hash_value('action')
                action_name = action_node.present? ? static_route_value(action_node) : '*'
                @routes.add_route(current_namespaces, controller_name, action_name) if action_name
              end
            else
              route_node =
                options.hash_values.find do |value_node|
                  value_node.node_type == :string_literal && value_node.to_s.include?('#')
                end
              if route_node.present?
                controller_name, action_name = route_node.to_s.split('#')
                @routes.add_route(current_namespaces, controller_name.underscore, action_name)
              end
            end
          when :string_literal, :symbol_literal
            if current_controller_name
              action_name = static_route_value(options)
              @routes.add_route(current_namespaces, current_controller_name, action_name) if action_name
            end
          else
            # do nothing
          end
        when 'root'
          options = node.arguments.all.last
          case options.node_type
          when :bare_assoc_hash
            route_node =
              options.hash_values.find do |value_node|
                value_node.node_type == :string_literal && value_node.to_s.include?('#')
              end
            if route_node.present?
              controller_name, action_name = route_node.to_s.split('#')
              @routes.add_route(current_namespaces, controller_name.underscore, action_name)
            end
          when :string_literal
            route_value = static_route_value(options)
            if route_value
              controller_name, action_name = route_value.split('#')
              @routes.add_route(current_namespaces, controller_name.underscore, action_name)
            end
          end
        else
          # nothing to do
        end
      end

      # TODO: should remove but breaks some tests
      # remember route for rails2.
      add_callback :start_command_call do |node|
        case node.message.to_s
        when 'resources'
          add_resources_routes(node)
        when 'resource'
          add_resource_routes(node)
        when 'namespace'
          # nothing to do
        else
          options = node.arguments.all.last
          if options.hash_value('controller').present?
            @controller_name = [:option, options.hash_value('controller').to_s]
          end
          action_name = options.hash_value('action').present? ? options.hash_value('action').to_s : '*'
          @routes.add_route(current_namespaces, current_controller_name, action_name)
        end
      end

      # remember the namespace.
      add_callback :start_method_add_block do |node|
        case node.message.to_s
        when 'namespace'
          @namespaces << node.arguments.all.first.to_s
          @controller_name = nil
        when 'scope'
          if node.arguments.all.last.hash_value('module').present?
            @namespaces << node.arguments.all.last.hash_value('module').to_s
          end
          @controller_name =
            if node.arguments.all.last.hash_value('controller').present?
              [:scope, node.arguments.all.last.hash_value('controller').to_s]
            else
              @controller_name.try(:first) == :scope ? @controller_name : nil
            end
        when 'with_options'
          argument = node.arguments.all.last
          if argument.node_type == :bare_assoc_hash && argument.hash_value('controller').present?
            @controller_name = [:with_option, argument.hash_value('controller').to_s]
          end
        else
          # do nothing
        end
      end

      # end of namespace call.
      add_callback :end_method_add_block do |node|
        case node.message.to_s
        when 'namespace'
          @namespaces.pop
        when 'scope'
          if node.arguments.all.last.hash_value('module').present?
            @namespaces.pop
          end
        else
          # do nothing
        end
      end

      # remember current controller name, used for nested resources.
      add_callback :start_do_block, :start_brace_block do |_node|
        @controller_names << @controller_name.try(:last)
      end

      # remove current controller name, and use upper lever resource name.
      add_callback :end_do_block, :end_brace_block do |_node|
        @controller_names.pop
      end

      %i[resources resource].each do |route_name|
        class_eval <<-EOF
        def add_#{route_name}_routes(node)
          resource_names = node.arguments.all.select { |argument| :symbol_literal == argument.node_type }
          resource_names.each do |resource_name|
            @controller_name = [:#{route_name}, node.arguments.all.first.to_s]
            options = node.arguments.all.last
            if options.hash_value("module").present?
              @namespaces << options.hash_value("module").to_s
            end
            if options.hash_value("controller").present?
              @controller_name = [:#{route_name}, options.hash_value("controller").to_s]
            end
            action_names = if options.hash_value("only").present?
                             get_#{route_name}_actions(options.hash_value("only").to_object)
                           elsif options.hash_value("except").present?
                             self.class.const_get(:#{route_name.to_s.upcase}_ACTIONS) - get_#{route_name}_actions(options.hash_value("except").to_object)
                           else
                             self.class.const_get(:#{route_name.to_s.upcase}_ACTIONS)
                           end
            action_names.each do |action_name|
              @routes.add_route(current_namespaces, current_controller_name, action_name)
            end

            member_routes = options.hash_value("member")
            if member_routes.present?
              action_names = :array == member_routes.node_type ? member_routes.to_object : member_routes.hash_keys
              action_names.each do |action_name|
                @routes.add_route(current_namespaces, current_controller_name, action_name)
              end
            end

            collection_routes = options.hash_value("collection")
            if collection_routes.present?
              action_names = :array == collection_routes.node_type ? collection_routes.to_object : collection_routes.hash_keys
              action_names.each do |action_name|
                @routes.add_route(current_namespaces, current_controller_name, action_name)
              end
            end
            if options.hash_value("module").present?
              @namespaces.pop
            end
          end
        end

        def get_#{route_name}_actions(action_names)
          case action_names
          when "all"
            self.class.const_get(:#{route_name.to_s.upcase}_ACTIONS)
          when "none"
            []
          else
            Array(action_names)
          end
        end

        def add_customize_routes
        end
        EOF
      end

      def current_namespaces
        @namespaces.dup
      end

      # Returns the static string value of a route node, or nil when the node is
      # missing or built with interpolation (e.g. "events##{action}").
      def static_route_value(node)
        return nil if node.nil?
        return nil if node.respond_to?(:interpolated?) && node.interpolated?

        value = node.to_s
        value.empty? ? nil : value
      end

      def current_controller_name
        @controller_names.last || @controller_name.try(:last)
      end
    end
  end
end

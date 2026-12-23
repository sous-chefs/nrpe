# frozen_string_literal: true

require 'shellwords'

provides :nrpe_check
unified_mode true

include NrpeCookbook::Helpers

# Name of the nrpe check, used for the filename and the command name
property :command_name, String, name_property: true
property :warning_condition, [Integer, String]
property :critical_condition, [Integer, String]
property :command, String
property :parameters, [String, Array]
property :config_file, String, default: lazy { "#{conf_dir}/nrpe.d/#{command_name}.cfg" }
property :file_owner, String
property :file_group, String
property :file_mode, String
property :template_cookbook, String
property :template_variables, Hash, default: {}
property :notify_service, [true, false], default: true
property :template, String
property :conf_dir, String, default: lazy { default_conf_dir }
property :plugin_dir, String, default: lazy { default_plugin_dir }
property :service_name, String, default: lazy { default_service_name(default_install_method) }
property :check_action, Symbol, equal_to: %i(reload restart), default: lazy { default_check_action }

default_action :add

action :add do
  declare_check_service if new_resource.notify_service

  if new_resource.template
    raise 'You cannot specify command and template!' if new_resource.command

    template new_resource.config_file do
      source new_resource.template
      cookbook new_resource.template_cookbook if new_resource.template_cookbook
      variables new_resource.template_variables
      owner new_resource.file_owner if new_resource.file_owner
      group new_resource.file_group if new_resource.file_group
      mode new_resource.file_mode if new_resource.file_mode
      sensitive new_resource.sensitive
      notifies new_resource.check_action, "service[#{new_resource.service_name}]" if new_resource.notify_service
    end
  else
    command = new_resource.command || "#{new_resource.plugin_dir}/#{new_resource.command_name}"
    file_contents = "command[#{new_resource.command_name}]=#{command}"
    file_contents += " -w #{new_resource.warning_condition}" unless new_resource.warning_condition.nil?
    file_contents += " -c #{new_resource.critical_condition}" unless new_resource.critical_condition.nil?
    arguments = new_resource.parameters
    arguments = Shellwords.join(arguments) if arguments.is_a?(Array)
    file_contents += " #{arguments}" unless arguments.to_s.empty?
    file_contents += "\n"

    file new_resource.config_file do
      owner new_resource.file_owner if new_resource.file_owner
      group new_resource.file_group if new_resource.file_group
      mode new_resource.file_mode if new_resource.file_mode
      sensitive new_resource.sensitive
      content file_contents
      notifies new_resource.check_action, "service[#{new_resource.service_name}]" if new_resource.notify_service
    end
  end
end

action :remove do
  declare_check_service if new_resource.notify_service

  file new_resource.config_file do
    sensitive new_resource.sensitive
    action :delete
    notifies new_resource.check_action, "service[#{new_resource.service_name}]", :delayed if new_resource.notify_service
  end
end

action_class do
  include NrpeCookbook::Helpers

  def declare_check_service
    service new_resource.service_name do
      action :nothing
      supports restart: true, reload: true, status: true
    end
  end
end

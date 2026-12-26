# frozen_string_literal: true

require 'spec_helper'

describe 'NRPE options' do
  platform 'ubuntu', '24.04'
  step_into :nrpe, :nrpe_check

  context 'with explicit hosts and custom paths' do
    recipe do
      nrpe 'main' do
        conf_dir '/srv/monitor'
        allowed_hosts [nil, ' ', ' 192.0.2.1 ', '192.0.2.1']
        search_hosts false
        config_mode '0640'
        packages 'agent' => { version: '2' }
      end
    end

    it { is_expected.to install_package('agent').with(version: '2') }
    it { is_expected.to create_directory('/srv/monitor/nrpe.d').with(recursive: true) }
    it { is_expected.to create_template('/srv/monitor/nrpe.cfg').with(mode: '0640') }
    it { is_expected.to render_file('/srv/monitor/nrpe.cfg').with_content(/^allowed_hosts=127.0.0.1,192.0.2.1,::1$/) }
  end

  context 'with standalone actions' do
    recipe do
      nrpe 'main' do
        action %i(stop disable)
      end
    end
    it { is_expected.to stop_service('nagios-nrpe-server') }
    it { is_expected.to disable_service('nagios-nrpe-server') }
    it { is_expected.not_to delete_file('/etc/nagios/nrpe.cfg') }
  end

  context 'with private checks' do
    recipe do
      nrpe_check 'storage' do
        config_file '/opt/checks/volume.cfg'
        parameters ['-p', '/data set']
        file_group 'ops'
        file_mode '0640'
        sensitive true
        notify_service false
      end
      nrpe_check 'template' do
        template 'volume.erb'
        template_cookbook 'monitor'
        template_variables(volume: 'home')
        file_mode '0640'
      end
      nrpe_check 'retired' do
        config_file '/opt/checks/old.cfg'
        action :remove
      end
    end
    it { is_expected.to create_file('/opt/checks/volume.cfg').with(group: 'ops', mode: '0640', sensitive: true) }
    it { is_expected.to create_file('/opt/checks/volume.cfg').with_content("command[storage]=/usr/lib/nagios/plugins/storage -p /data\\ set\n") }
    it { is_expected.to create_template('/etc/nagios/nrpe.d/template.cfg').with(cookbook: 'monitor', variables: { volume: 'home' }, mode: '0640') }
    it { is_expected.to delete_file('/opt/checks/old.cfg') }
    it { expect(chef_run.file('/opt/checks/volume.cfg')).not_to notify('service[nagios-nrpe-server]') }
  end
end

describe 'cross-environment discovery on Chef Solo' do
  platform 'ubuntu', '24.04'
  step_into :nrpe

  before { allow(Chef::Config).to receive(:[]).and_call_original }

  recipe do
    nrpe 'solo' do
      action :configure
      multi_environment_monitoring true
    end
  end

  it 'uses loopback hosts without querying the server' do
    allow(Chef::Config).to receive(:[]).with(:solo).and_return(true)
    expect_any_instance_of(Chef::Provider).not_to receive(:search)
    expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content(/^allowed_hosts=127.0.0.1,::1$/)
  end
end

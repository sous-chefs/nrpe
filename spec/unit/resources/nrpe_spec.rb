# frozen_string_literal: true

require 'spec_helper'

describe 'nrpe' do
  step_into :nrpe

  context 'on Ubuntu 24.04 with defaults' do
    platform 'ubuntu', '24.04'

    recipe do
      nrpe 'default'
    end

    it { is_expected.to install_package('nagios-nrpe-server') }
    it { is_expected.to install_package('nagios-plugins') }
    it { is_expected.to install_package('nagios-plugins-basic') }
    it { is_expected.to install_package('nagios-plugins-standard') }
    it { is_expected.to create_directory('/etc/nagios/nrpe.d').with(group: 'nagios', mode: '0750') }
    it { is_expected.to create_template('/etc/nagios/nrpe.cfg').with(group: 'nagios') }
    it { is_expected.to enable_service('nagios-nrpe-server') }
    it { is_expected.to start_service('nagios-nrpe-server') }

    it 'renders the default nrpe config' do
      expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content('nrpe_user=nagios')
      expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content('nrpe_group=nagios')
      expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content('allowed_hosts=127.0.0.1,::1')
      expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content('command_timeout=60')
      expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content('server_port=5666')
    end
  end

  context 'on Ubuntu 24.04 with custom properties' do
    platform 'ubuntu', '24.04'

    recipe do
      nrpe 'default' do
        allow_bash_command_substitution 0
        allowed_hosts %w(10.0.0.10 10.0.0.11)
        connection_timeout 20
        package_options '--no-install-recommends'
      end
    end

    it { is_expected.to install_package('nagios-nrpe-server').with(options: ['--no-install-recommends']) }

    it 'renders property-driven config' do
      expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content('allow_bash_command_substitution=0')
      expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content('connection_timeout=20')
      expect(chef_run).to render_file('/etc/nagios/nrpe.cfg').with_content('allowed_hosts=10.0.0.10,10.0.0.11,127.0.0.1,::1')
    end
  end

  context 'on AlmaLinux 9 with package install' do
    platform 'almalinux', '9'

    recipe do
      nrpe 'default'
    end

    it { is_expected.to install_package('epel-release') }
    it { is_expected.to install_package('nrpe') }
    it { is_expected.to install_package('nagios-plugins-disk') }
    it { is_expected.to install_package('nagios-plugins-load') }
    it { is_expected.to install_package('nagios-plugins-procs') }
    it { is_expected.to install_package('nagios-plugins-users') }
    it { is_expected.to start_service('nrpe') }
  end

  context 'with source install' do
    platform 'ubuntu', '24.04'

    before do
      stub_command('/usr/sbin/nrpe --version | grep 4.1.3').and_return(false)
    end

    recipe do
      nrpe 'default' do
        install_method 'source'
      end
    end

    it { is_expected.to install_build_essential('nrpe') }
    it { is_expected.to install_package('libssl-dev') }
    it { is_expected.to create_group('nagios') }
    it { is_expected.to create_user('nagios').with(system: true, group: 'nagios') }
    it { is_expected.to run_bash('compile-nagios-nrpe') }
    it { is_expected.to run_bash('compile-monitoring-plugins') }

    it 'pins the default release and keeps upstream as a fallback' do
      expect(chef_run).to create_remote_file("#{Chef::Config[:file_cache_path]}/monitoring-plugins-2.4.0.tar.gz").with(
        source: %w(https://deb.debian.org/debian/pool/main/m/monitoring-plugins/monitoring-plugins_2.4.0.orig.tar.gz
                   https://www.monitoring-plugins.org/download/monitoring-plugins-2.4.0.tar.gz),
        checksum: 'd75d5eb029597e411b9708afc5635768137018853cd1d90d000323c2831de40f'
      )
    end

    context 'on Debian-family ARM64 systems' do
      automatic_attributes['kernel']['machine'] = 'aarch64'

      it 'locates the native SSL libraries' do
        expect(chef_run.bash('compile-nagios-nrpe').code).to include('--with-ssl-lib=/usr/lib/aarch64-linux-gnu')
      end
    end

    context 'with a private mirror' do
      recipe do
        nrpe 'custom' do
          install_method 'source'
          plugins_url 'https://example.org/plugins'
          plugins_checksum 'a' * 64
        end
      end

      it 'uses only the requested source and checksum' do
        expect(chef_run).to create_remote_file_if_missing("#{Chef::Config[:file_cache_path]}/monitoring-plugins-2.4.0.tar.gz").with(
          source: ['https://example.org/plugins/monitoring-plugins-2.4.0.tar.gz'], checksum: 'a' * 64
        )
      end
    end

    context 'with a different version' do
      recipe do
        nrpe 'custom' do
          install_method 'source'
          plugins_version '2.3.3'
        end
      end

      it 'does not reuse the release checksum' do
        expect(chef_run).to create_remote_file_if_missing("#{Chef::Config[:file_cache_path]}/monitoring-plugins-2.3.3.tar.gz").with(
          source: ['https://www.monitoring-plugins.org/download/monitoring-plugins-2.3.3.tar.gz'], checksum: nil
        )
      end
    end
  end

  context 'with action :remove' do
    platform 'ubuntu', '24.04'

    recipe do
      nrpe 'default' do
        action :remove
      end
    end

    it { is_expected.to stop_service('nagios-nrpe-server') }
    it { is_expected.to disable_service('nagios-nrpe-server') }
    it { is_expected.to delete_file('/etc/nagios/nrpe.cfg') }
    it { is_expected.to delete_directory('/etc/nagios/nrpe.d') }
    it { is_expected.to remove_package(%w(nagios-nrpe-server nagios-plugins nagios-plugins-basic nagios-plugins-standard)) }
  end
end

# frozen_string_literal: true

require 'spec_helper'
require_relative '../libraries/helpers'

describe NrpeCookbook::Helpers do
  subject(:helper) do
    Class.new do
      include NrpeCookbook::Helpers
      attr_accessor :node

      def platform?(*)
        false
      end

      def platform_family?(*families)
        families.include?(node['platform_family'])
      end

      def systemd?
        true
      end
    end.new
  end

  before do
    helper.node = {
      'platform_family' => 'debian',
      'kernel' => {
        'machine' => 'x86_64',
      },
    }
  end

  it 'returns Debian package defaults' do
    expect(helper.default_install_method).to eq('package')
    expect(helper.default_conf_dir).to eq('/etc/nagios')
    expect(helper.default_service_name('package')).to eq('nagios-nrpe-server')
  end
end

describe 'allowed host directives' do
  subject(:helper) { Object.new.extend(NrpeCookbook::Helpers) }

  it 'preserves every host across parser-sized lines' do
    hosts = (1..220).map { |n| "192.168.100.#{n}" }
    lines = helper.allowed_host_lines(hosts.reverse, nil)
    expect(lines.size).to be > 1
    expect(lines.flat_map { |line| line.split(',') }).to eq(hosts.sort)
    expect(lines.map { |line| "allowed_hosts=#{line}\n".bytesize }.max).to be <= 2046
  end

  it 'deduplicates individual members of comma-separated groups' do
    expect(helper.allowed_host_lines([' ::1 , localhost ', '::1'], 2)).to eq(['::1,localhost'])
  end

  it 'reports malformed entries before rendering directives' do
    [42, "localhost\n", "a\0b", 'x' * 2048].each do |host|
      expect { helper.allowed_host_lines([host], nil) }.to raise_error(ArgumentError, /allowed_hosts/)
    end
  end

  it 'reports the observed count when a configured maximum is exceeded' do
    expect { helper.allowed_host_lines(%w(a b c), 2) }.to raise_error(ArgumentError, /3 distinct hosts.*2/)
  end
end

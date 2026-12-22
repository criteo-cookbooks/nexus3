property :instance_name, String, name_property: true
property :nexus3_user, [String, NilClass], default: lazy { node['nexus3']['user'] }
property :nexus3_uid, [String, Integer, NilClass], default: lazy { node['nexus3']['uid'] }
property :nexus3_group, [String, NilClass], default: lazy { node['nexus3']['group'] }
property :nexus3_gid, [String, Integer, NilClass], default: lazy { node['nexus3']['gid'] }
property :nexus3_additional_groups, [Array, NilClass], default: lazy { node['nexus3']['additional_groups'] }
property :nexus3_password, String, sensitive: true, default: lazy { node['nexus3']['api']['password'] } # Admin password
property :version, String, default: lazy { node['nexus3']['version'] }
property :url, [String, NilClass], default: lazy { node['nexus3']['url'] }
property :checksum, [String, NilClass], default: lazy { node['nexus3']['checksum'] }
property :nexus3_home, String, default: lazy { node['nexus3']['home'] }
property :path, String, default: lazy { node['nexus3']['path'] }
property :data, String, default: lazy { node['nexus3']['data'] }
# Name of service used as property for nexus3_service; can be instance_name or something different
# like version number.
property :service_name, String, default: lazy { instance_name }
property :properties_variables, Hash, default: lazy { node['nexus3']['properties_variables'] }
property :vmoptions_variables, Hash, default: lazy { node['nexus3']['vmoptions_variables'] }
property :bundled_jdk_vmoptions_variables, Hash, default: lazy { node['nexus3']['bundled_jdk_vmoptions_variables'] }
property :outbound_proxy, [Hash, NilClass], sensitive: true, default: lazy { node['nexus3']['outbound_proxy'] }
property :license_fingerprint, [String, NilClass], default: lazy { node['nexus3']['license_fingerprint'] }
property :license, [String, NilClass], sensitive: true, default: lazy { node['nexus3']['license'] }
property :plugins, Hash, default: lazy { node['nexus3']['plugins'] }
property :logback_variables, Hash, default: lazy { node['nexus3']['logback_variables'] }
property :accept_eula, [true, false], default: lazy { node['nexus3']['accept_eula'] }

action :install do # rubocop:disable Metrics/BlockLength
  install_dir = ::File.join(new_resource.path, "nexus-#{new_resource.version}")

  group new_resource.nexus3_group do
    gid new_resource.nexus3_gid unless new_resource.nexus3_gid.nil?
  end

  user new_resource.nexus3_user do
    comment 'Nexus 3 user'
    group new_resource.nexus3_group
    home new_resource.nexus3_home
    manage_home false # is linked to install_dir below
    shell '/bin/bash'
    uid new_resource.nexus3_uid unless new_resource.nexus3_uid.nil?
  end

  new_resource.nexus3_additional_groups.to_a.each do |gr|
    group "add #{new_resource.nexus3_user} user to #{gr} group" do
      group_name gr
      action :modify
      append true
      members [new_resource.nexus3_user]
      not_if { platform?('windows') }
    end
  end

  # Install Nexus3 software
  ark "nexus-#{new_resource.version}" do
    action :put
    url download_url
    checksum new_resource.checksum unless new_resource.checksum.nil?
    path new_resource.path
    owner new_resource.nexus3_user
    group new_resource.nexus3_group
  end

  # Setup directories
  [install_dir, new_resource.data, ::File.join(new_resource.data, 'etc')].each do |dir|
    directory dir do
      recursive true
      owner new_resource.nexus3_user
      group new_resource.nexus3_group
      mode '0755'
    end
  end

  port = new_resource.properties_variables['application-port']
  blocker = "block until Nexus #{new_resource.service_name}@#{port} operational"

  # Install configuration from templates
  template ::File.join(install_dir, 'bin', 'nexus.rc') do
    source 'nexus.rc.erb'
    variables(user: new_resource.nexus3_user)
    mode '0644'
    owner new_resource.nexus3_user
    group new_resource.nexus3_group
    cookbook 'nexus3'
    notifies :restart, "nexus3_service[#{new_resource.service_name}]", :delayed
    notifies :run, "ruby_block[#{blocker}]", :delayed
  end

  vars = new_resource.vmoptions_variables.dup
  if bundled_jdk?(new_resource.version.to_s)
    vars.delete_if { |k, _| java8_only_vmoptions.include?(k) }
    new_resource.bundled_jdk_vmoptions_variables.each { |k, v| vars[k] = v unless vars.key?(k) }
  end

  vars['XX:LogFile'] ||= ::File.join(new_resource.data, 'log', 'jvm.log')
  vars['Dkaraf.data'] ||= new_resource.data
  vars['Djava.io.tmpdir'] ||= ::File.join(new_resource.data, 'tmp')

  vmoptions = vars.map do |k, v|
    v.nil? ? "-#{k}\n" : "-#{k}=#{v}\n"
  end

  file ::File.join(install_dir, 'bin', 'nexus.vmoptions') do
    owner new_resource.nexus3_user
    group new_resource.nexus3_group
    mode '0644'
    content vmoptions.join
    notifies :restart, "nexus3_service[#{new_resource.service_name}]", :delayed
    notifies :run, "ruby_block[#{blocker}]", :delayed
  end

  file ::File.join(new_resource.data, 'etc', 'nexus.properties') do
    content new_resource.properties_variables.map { |k, v| "#{k}=#{v}" }.join("\n")
    mode '0644'
    user new_resource.nexus3_user
    group new_resource.nexus3_group
    notifies :restart, "nexus3_service[#{new_resource.service_name}]", :delayed
    notifies :run, "ruby_block[#{blocker}]", :delayed
  end

  directory ::File.join(new_resource.data, 'etc', 'logback') do
    mode '0755'
    owner new_resource.nexus3_user
    group new_resource.nexus3_group
  end

  template ::File.join(new_resource.data, 'etc', 'logback', 'logback.xml') do
    source new_resource.logback_variables['source']
    cookbook new_resource.logback_variables['cookbook']
    mode '0644'
    owner new_resource.nexus3_user
    group new_resource.nexus3_group
    variables(config: new_resource.logback_variables['config'])
    notifies :restart, "nexus3_service[#{new_resource.service_name}]", :delayed
    notifies :run, "ruby_block[#{blocker}]", :delayed
    not_if { new_resource.logback_variables.empty? }
  end

  # Install plugins
  new_resource.plugins.each do |name, config|
    plugin_file_path = ::File.join(install_dir, 'deploy', "#{config['name'] || name}-bundle.kar")
    remote_file plugin_file_path do
      source config['source']
      checksum config['checksum']
      owner new_resource.nexus3_user
      action((config['action'] || :create).to_sym)
      notifies :restart, "nexus3_service[#{new_resource.service_name}]", :delayed
      notifies :run, "ruby_block[#{blocker}]", :delayed
    end
  end

  license_file_path = new_resource.properties_variables['nexus.licenseFile']
  license_already_installed = !license_file_path.nil? && ::File.exist?(license_file_path)

  directory "license directory for #{new_resource.instance_name}" do
    path(lazy { ::File.dirname(license_file_path) })
    recursive true
    owner     'root'
    group     'root'
    mode      '0755'
    only_if { !new_resource.license.nil? && !license_file_path.nil? }
  end

  file "license for #{new_resource.instance_name}" do
    action    :create
    path      license_file_path
    owner     'root'
    group     new_resource.nexus3_group
    mode      '0640'
    sensitive true
    content(lazy { ::Base64.decode64(new_resource.license) })
    notifies :update, 'nexus3_license[update installed license]', :delayed if license_already_installed
    only_if { !new_resource.license.nil? && !license_file_path.nil? }
  end

  link new_resource.nexus3_home do
    to install_dir
    owner new_resource.nexus3_user
    group new_resource.nexus3_group
  end

  nexus3_service new_resource.service_name.to_s do
    install_dir install_dir
    nexus3_user new_resource.nexus3_user
    nexus3_group new_resource.nexus3_group
    action :enable
  end

  pwchanger = "admin_change_password for #{new_resource.service_name}@#{port}"
  eula = "accept EULA for #{new_resource.service_name}@#{port}"

  # Allow for Nexus to fully start before moving on.
  ruby_block blocker do
    block do
      Chef::Log.info "Waiting until Nexus #{new_resource.service_name} is listening on port #{port}"
      wait_until_ready!(::Nexus3::Api.endpoint(port), node['nexus3']['api']['wait'])
    end
    action :nothing
    notifies :create, "nexus3_api[#{pwchanger}]", :delayed
    notifies :run, "nexus3_api[#{pwchanger}]", :delayed
    notifies :accept, "nexus3_eula[#{eula}]", :delayed if new_resource.accept_eula
    notifies new_resource.outbound_proxy ? :create : :delete, 'nexus3_outbound_proxy[default]', :delayed
  end

  passwd_file = ::File.join(new_resource.data, 'admin.password')

  nexus3_api pwchanger do
    script_name 'change_admin_password'
    content "security.securitySystem.changePassword('admin', args)"
    args new_resource.nexus3_password
    api_client(lazy { ::Nexus3::Api.local(port, 'admin', ::File.read(passwd_file)) })
    only_if { ::File.exist? passwd_file }
    action :nothing
    notifies :delete, "file[#{passwd_file}]", :delayed
  end

  file passwd_file do
    action :nothing
  end

  # Configure outbound proxy (triggered after password changed)
  nexus3_outbound_proxy 'default' do
    action :nothing
    config new_resource.outbound_proxy unless new_resource.outbound_proxy.nil?
    api_client(lazy { ::Nexus3::Api.local(port, 'admin', new_resource.nexus3_password) })
  end

  nexus3_eula eula do
    action :nothing
    api_client(lazy { ::Nexus3::Api.local(port, 'admin', new_resource.nexus3_password) })
  end

  nexus3_license 'update installed license' do
    action :nothing
    fingerprint new_resource.license_fingerprint
    license new_resource.license
    api_client(lazy { ::Nexus3::Api.local(port, 'admin', new_resource.nexus3_password) })
  end
end

action_class do
  def download_url
    return new_resource.url unless new_resource.url.nil? || new_resource.url.empty?

    "https://download.sonatype.com/nexus/3/#{archive_name(new_resource.version.to_s)}"
  end

  # Options that Java 17+ rejects or that only Karaf-based Nexus used
  def java8_only_vmoptions
    %w[XX:+UnsyncloadClass Djava.endorsed.dirs Dkaraf.etc Dkaraf.startLocalConsole]
  end

  # Nexus 3.78+ archives bundle the JDK they run on (Java 17+)
  def bundled_jdk?(version)
    ::Gem::Version.new(version.split('-').first) >= ::Gem::Version.new('3.78.0')
  end

  # Sonatype renamed the archives when it started bundling a JDK (3.78.0),
  # then again in 3.79.1.
  def archive_name(version)
    release = ::Gem::Version.new(version.split('-').first)
    windows = platform?('windows')
    if release < ::Gem::Version.new('3.78.0')
      windows ? "nexus-#{version}-win64.zip" : "nexus-#{version}-unix.tar.gz"
    elsif release < ::Gem::Version.new('3.79.1')
      windows ? "nexus-win-x86-64-#{version}.zip" : "nexus-unix-x86-64-#{version}.tar.gz"
    elsif windows
      "nexus-#{version}-win-x86_64.zip"
    else
      arch = node['kernel']['machine'] == 'aarch64' ? 'aarch_64' : 'x86_64'
      "nexus-#{version}-linux-#{arch}.tar.gz"
    end
  end

  include ::Nexus3::Helper
end

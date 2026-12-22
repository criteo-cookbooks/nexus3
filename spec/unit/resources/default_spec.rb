require 'spec_helper'

describe 'nexus3_test::default' do
  url = 'https://download.sonatype.com/nexus/3/'

  {
    '3.64.0-04' => 'nexus-3.64.0-04-unix.tar.gz',
    '3.78.0-14' => 'nexus-unix-x86-64-3.78.0-14.tar.gz',
    '3.87.4-01' => 'nexus-3.87.4-01-linux-x86_64.tar.gz'
  }.each do |version, archive|
    context "linux with Nexus #{version}" do
      let(:chef_run) do
        ChefSpec::SoloRunner.new(platform: 'centos', version: CENTOS_VERSION, step_into: 'nexus3') do |node|
          node.normal['nexus3']['version'] = version
        end.converge(described_recipe)
      end

      it "downloads #{archive}" do
        expect(chef_run).to put_ark("nexus-#{version}").with(url: url + archive)
      end
    end
  end

  context 'linux aarch64' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(platform: 'centos', version: CENTOS_VERSION, step_into: 'nexus3') do |node|
        node.automatic['kernel']['machine'] = 'aarch64'
        node.normal['nexus3']['version'] = '3.87.4-01'
      end.converge(described_recipe)
    end

    it 'downloads the aarch_64 archive' do
      expect(chef_run).to put_ark('nexus-3.87.4-01').with(url: "#{url}nexus-3.87.4-01-linux-aarch_64.tar.gz")
    end
  end

  {
    '3.64.0-04' => 'nexus-3.64.0-04-win64.zip',
    '3.78.0-14' => 'nexus-win-x86-64-3.78.0-14.zip',
    '3.87.4-01' => 'nexus-3.87.4-01-win-x86_64.zip'
  }.each do |version, archive|
    context "windows with Nexus #{version}" do
      let(:chef_run) do
        ChefSpec::SoloRunner.new(platform: 'windows', version: '2012R2', step_into: 'nexus3') do |node|
          node.normal['nexus3']['version'] = version
        end.converge(described_recipe)
      end

      it "downloads #{archive}" do
        expect(chef_run).to put_ark("nexus-#{version}").with(url: url + archive)
      end
    end
  end

  context 'linux with Nexus 3.70.4-02-java8 (system Java 8)' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(platform: 'centos', version: CENTOS_VERSION, step_into: 'nexus3') do |node|
        node.normal['nexus3']['version'] = '3.70.4-02-java8'
      end.converge(described_recipe)
    end

    it 'keeps the JVM options of cookbook 5.x' do
      expect(chef_run).to render_file('/opt/nexus-3.70.4-02-java8/bin/nexus.vmoptions').with_content(<<~VMOPTIONS)
        -Xms4G
        -Xmx4G
        -XX:+HeapDumpOnOutOfMemoryError
        -XX:+UnlockDiagnosticVMOptions
        -XX:+UnsyncloadClass
        -XX:+LogVMOutput
        -XX:MaxDirectMemorySize=39158M
        -Dkaraf.etc=etc/karaf
        -Dkaraf.base=.
        -Dkaraf.home=.
        -Dkaraf.startLocalConsole=false
        -Djava.net.preferIPv4Stack=true
        -Djava.endorsed.dirs=lib/endorsed
        -XX:LogFile=/opt/sonatype-work/nexus3/log/jvm.log
        -Dkaraf.data=/opt/sonatype-work/nexus3
        -Djava.io.tmpdir=/opt/sonatype-work/nexus3/tmp
      VMOPTIONS
    end
  end

  context 'linux with Nexus 3.87.4-01 (bundled JDK)' do
    let(:chef_run) do
      ChefSpec::SoloRunner.new(platform: 'centos', version: CENTOS_VERSION, step_into: 'nexus3') do |node|
        node.normal['nexus3']['version'] = '3.87.4-01'
      end.converge(described_recipe)
    end
    let(:vmoptions) { '/opt/nexus-3.87.4-01/bin/nexus.vmoptions' }

    it 'adds the Java 17+ options' do
      expect(chef_run).to render_file(vmoptions).with_content(%r{^--add-opens=java.base/java.lang=ALL-UNNAMED$})
      expect(chef_run).to render_file(vmoptions).with_content(/^-Dkaraf.data=/)
    end

    it 'drops the Java 8 only options' do
      expect(chef_run).not_to render_file(vmoptions).with_content(/UnsyncloadClass|endorsed|karaf\.etc|startLocalConsole/)
    end
  end
end

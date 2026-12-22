require 'chefspec'
require 'chefspec/policyfile'
require 'rexml/document'
require 'webmock/rspec'

VER = '3.64.0-04'.freeze
CACHE = Chef::Config[:file_cache_path]
CENTOS_VERSION = '7.8.2003'.freeze

def api_response(code, result = {})
  { status: code, headers: { 'Content-Type' => 'application/json' }, body: JSON.generate(result) }
end

def repo_response(reponame)
  api_response(200, result: JSON.generate(repositoryName: reponame,
                                          recipeName: 'maven2-hosted', online: true, attributes: {}))
end

def user_response(username)
  api_response(200, result: JSON.generate(username: username,
                                          password: 'test-1',
                                          first_name: '',
                                          last_name: '',
                                          email: '',
                                          roles: []))
end

def role_response(rolename)
  api_response(200, result: JSON.generate(role: rolename,
                                          description: 'desc-spec', roles: %w[role-spec1 role-spec2],
                                          privileges: %w[priv-spec-1 priv-spec-2]))
end

def task_response(taskname)
  api_response(200, result: JSON.generate(name: taskname),
                    source: 'println("Hello, World!");')
end

RSpec.configure do |config|
  # Disable all http requests
  WebMock.disable_net_connect!(allow: /supermarket.chef.io|supermarket-production-cookbooks.s3.amazonaws.com|files.opscode.com/i)
  config.before(:each) do
    # Reset http stubs
    WebMock.reset!
  end
end

ChefSpec::Coverage.start!

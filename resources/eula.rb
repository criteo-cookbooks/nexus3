# Accepts the End User License Agreement, which Nexus Community Edition 3.77+
# requires before components can be uploaded or fetched.
property :api_client, ::Nexus3::Api, identity: true, desired_state: false, default: lazy { ::Nexus3::Api.default(node) }

action :accept do
  eula = current_eula
  if eula.nil?
    ::Chef::Log.info "#{new_resource.api_client} has no EULA to accept"
  elsif !eula['accepted']
    converge_by('Accepting the Nexus EULA') do
      new_resource.api_client.request(:post, 'system/eula', data: { accepted: true, disclaimer: eula['disclaimer'] })
    end
  end
end

action_class do
  # nil when Nexus has no EULA endpoint (before 3.77, Pro edition)
  def current_eula
    JSON.parse(new_resource.api_client.request(:get, 'system/eula'))
  rescue ::Nexus3::ApiError => e
    raise unless e.message.start_with?('HTTP_STATUS=404')

    nil
  end

  def whyrun_supported?
    true
  end
end

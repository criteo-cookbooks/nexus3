source 'https://rubygems.org'

group :unit_test do
  gem 'chef', '~> 18.0'
  gem 'fakefs', '>= 2.5.0'
  gem 'webmock', '>= 3.13.0'

  # TODO: Unpin chefspec and remove rspec pin once chefspec integrates breaking rspec-expectations change
  gem 'chefspec', '= 9.3.6'
  gem 'rspec-expectations', '= 3.12.3'
end

group :integration do
  gem 'inspec-core', '~> 5.22' # InSpec >= 6 needs a license key
  gem 'kitchen-dokken', '>= 2.22.2'
  gem 'kitchen-inspec', '>= 2.6.2'
  gem 'kitchen-vagrant', '>= 1.14.2'
  gem 'test-kitchen', '>= 3.5.1'
end

group :lint do
  gem 'foodcritic', '>= 16.3.0'
  gem 'rubocop'
end

# Usage:
# In your recipe:
#   nexus3 'foo' do
#     nexus3_user 'nexus'
#     nexus3_group 'nexus'
#     # Add other properties as you see fit
#   end
#
# Since ark 7.0 the ark resource installs its own prerequisites and the
# ark::default recipe no longer exists. This recipe is kept, empty, for
# cookbooks that still include it.

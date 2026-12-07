require 'voxpupuli/acceptance/spec_helper_acceptance'

configure_beaker do |host|
  # The omnibus installer use the following algorithm to know what to do.
  # https://gitlab.com/gitlab-org/omnibus-gitlab/blob/master/files/gitlab-cookbooks/runit/recipes/default.rb
  # If this peace of code trigger docker case, the installer hang indefinitly.
  pp = %(
    file {'/.dockerenv':
      ensure => absent,
    }
    package { ['curl']:
      ensure => present,
    }
  )

  apply_manifest_on(host, pp, catch_failures: true)

  # https://gitlab.com/gitlab-org/omnibus-gitlab/issues/2229
  # There is no /usr/share/zoneinfo in latest Docker image for ubuntu 16.04
  # Gitlab installer fail without this file
  tzdata = %(
    package { ['tzdata']:
      ensure => present,
    }
  )

  apply_manifest_on(host, tzdata, catch_failures: true)

  # apt::keyring installs the GitLab key from https://packages.gitlab.com/gpg.key.
  # OpenVox uses the Last-Modified header as the checksum for http sources when
  # the server sends no checksum header, and packages.gitlab.com regenerates
  # that file regularly. Every apply then rewrites
  # /etc/apt/keyrings/gitlab_ce.asc and the idempotency test fails.
  # Preseed the key with a later mtime so the suite does not depend on when the
  # file was last regenerated upstream.
  keyring = %(
    exec { 'gitlab_apt_keyring_preseed':
      command => ['/bin/sh', '-c', 'mkdir -p /etc/apt/keyrings && curl -fsSL https://packages.gitlab.com/gpg.key -o /etc/apt/keyrings/gitlab_ce.asc && touch --date="+1 day" /etc/apt/keyrings/gitlab_ce.asc'],
      creates => '/etc/apt/keyrings/gitlab_ce.asc',
      path    => ['/usr/bin', '/bin'],
    }
  )

  apply_manifest_on(host, keyring, catch_failures: true)
end

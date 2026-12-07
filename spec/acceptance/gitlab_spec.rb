require 'spec_helper_acceptance'

# The acceptance node runs in a container (docker or lxc). Kernel parameters
# are read-only there, and the gitlab-ce post-install script fails on
# `sysctl -e --system` with "permission denied" for privileged keys.
# package['modify_kernel_parameters'] = false keeps the package from applying
# and reloading /etc/sysctl.d.
describe 'gitlab class' do
  context 'default parameters' do
    it 'idempotently with no errors' do
      pp = <<-EOS
      class { 'gitlab':
        external_url => "http://${facts['networking']['fqdn']}",
        package      => { 'modify_kernel_parameters' => false },
      }
      EOS

      result = apply_manifest(pp, catch_failures: true)

      # gitlab-ctl reconfigure emits a warning if the LD_LIBRARY_PATH
      # is set, even if it is empty.
      expect(result.stdout).not_to match(%r{LD_LIBRARY_PATH was found})

      apply_manifest(pp, catch_changes: true)

      shell('sleep 15') # give it some time to start up
    end

    describe package('gitlab-ce') do
      it { is_expected.to be_installed }
    end

    describe file('/etc/gitlab/initial_root_password') do
      it { is_expected.to be_file }
      its(:content) { is_expected.to match %r{^Password: ...................} }
    end

    describe command('curl -s -S http://127.0.0.1:80/users/sign_in') do
      its(:exit_status) { is_expected.to eq 0 }
      its(:stdout) { is_expected.to match %r{<div class="js-non-oauth-login">} }
    end
  end

  context 'with service_manage' do
    let(:pp) do
      <<-EOS
      class { 'gitlab':
        external_url   => "http://${facts['networking']['fqdn']}",
        package        => { 'modify_kernel_parameters' => false },
        service_manage => true,
      }
      EOS
    end

    it 'applies idempotently with no errors' do
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    it 'starts GitLab again after gitlab-ctl stop' do
      # gitlab-ctl stop exits non-zero when a service (puma) takes more than
      # 7 seconds to stop: wait until every service is down
      shell('gitlab-ctl stop || true')
      shell('timeout 300 sh -c "while gitlab-ctl status | grep ^run: >/dev/null; do sleep 2; done"')
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    it 'starts GitLab again after systemctl stop gitlab-runsvdir' do
      shell('systemctl stop gitlab-runsvdir')
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    describe service('gitlab-runsvdir') do
      it { is_expected.to be_running }
      it { is_expected.to be_enabled }
    end

    describe command('gitlab-ctl status') do
      its(:exit_status) { is_expected.to eq 0 }
    end
  end
end

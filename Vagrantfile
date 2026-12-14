# Local test VM for loomio_ynh: YunoHost 13 on Debian 13 by default,
# YunoHost 12 on Debian 12 with YNH_VERSION=12.
# Use tests/vagrant/vm.sh instead of calling vagrant directly: it keeps full
# logs in logs/ and prints only a short summary.

ynh_version = ENV.fetch("YNH_VERSION", "13")
box, ip = {
  "13" => ["bento/debian-13", "192.168.56.30"],
  "12" => ["debian/bookworm64", "192.168.56.31"],
}.fetch(ynh_version)

Vagrant.configure("2") do |config|
  config.vm.box = box
  config.vm.hostname = "loomio-test"
  config.vm.network "private_network", ip: ip

  config.vm.synced_folder ".", "/vagrant", type: "rsync",
    rsync__exclude: [".git/", ".vagrant/", ".vagrant-ynh12/", "logs/", "IDEA.md"]

  config.vm.provider "virtualbox" do |vb|
    vb.name = ynh_version == "13" ? "loomio-ynh-test" : "loomio-ynh-test-#{ynh_version}"
    vb.memory = Integer(ENV.fetch("VM_MEMORY", 4096))
    vb.cpus = Integer(ENV.fetch("VM_CPUS", 4))
  end

  # Reboot so that the kernel upgraded by the YunoHost installer is running
  config.vm.provision "shell", path: "tests/vagrant/provision.sh", args: [ynh_version], reboot: true
end

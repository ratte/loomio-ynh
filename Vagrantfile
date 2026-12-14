# Local test VM for loomio_ynh (YunoHost 13 on Debian 13 "trixie").
# Use tests/vagrant/vm.sh instead of calling vagrant directly: it keeps full
# logs in logs/ and prints only a short summary.

Vagrant.configure("2") do |config|
  config.vm.box = "bento/debian-13"
  config.vm.hostname = "loomio-test"
  config.vm.network "private_network", ip: "192.168.56.30"

  config.vm.synced_folder ".", "/vagrant", type: "rsync",
    rsync__exclude: [".git/", ".vagrant/", "logs/", "IDEA.md"]

  config.vm.provider "virtualbox" do |vb|
    vb.name = "loomio-ynh-test"
    vb.memory = Integer(ENV.fetch("VM_MEMORY", 4096))
    vb.cpus = Integer(ENV.fetch("VM_CPUS", 4))
  end

  # Reboot so that the kernel upgraded by the YunoHost installer is running
  config.vm.provision "shell", path: "tests/vagrant/provision.sh", reboot: true
end

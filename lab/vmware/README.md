# VMware source with Vagrant

Run from this directory on the Windows workstation:

```powershell
vagrant up --provider=vmware_desktop
vagrant status
```

The pinned community image is [Windows Server 2022 Standard 2607.0.0](https://packer.gusztavvargadr.me/images/windows-server/2022-standard/). It is a development base box, not a hardened enterprise image. The provider and VMware utility must be installed; the current workstation has Vagrant 2.4.9 and `vagrant-vmware-desktop` 3.0.5.

The VM is named `ECMA-SQL01`, has four vCPUs and 8 GB RAM, and uses VMware NAT. Vagrant connects to WinRM directly at the guest's private NAT address; SSH, RDP and WinRM host port forwarding are disabled. SQL TCP and the guest SSH service are disabled. The provider runs headless; the VM can be opened in VMware Workstation when interactive login is needed.

Provisioning installs SQL Server 2022 Developer, SqlPackage, Azure CLI and the SqlServer PowerShell module. It retrieves the SQL ISO URL from the signed Microsoft bootstrap's embedded manifest, checks the media size and validates the mounted setup executable's Microsoft signature. It creates a synthetic `OmsLab` database and runs the invoice process twice, comparing complete ordered row snapshots. A rerun preserves an existing database. The script does not claim success for skipped tests.

Only `sql/` and `scripts/` are copied into the guest. Terraform state, Azure configuration, tokens and the rest of the host repository are not shared. The base image's development account is `vagrant`; use the publisher's documented credentials for this disposable NAT-isolated VM, and do not use them for production or a bridged VM.

To open the existing guest console in VMware Workstation, use **File > Open** with the VMX path returned by `Get-Content .vagrant/machines/default/vmware_desktop/id`. Keep Vagrant responsible for this VM's lifecycle and hardware configuration.

Inspect results:

```powershell
vagrant winrm -c 'Get-Content C:\Lab\evidence\provision-result.json'
vagrant winrm -c 'Get-Content C:\Lab\evidence\batch-idempotency.txt'
```

If an installer requests a reboot, `C:\Lab\reboot-required.txt` records it. Use `vagrant reload`, then verify the SQL service and evidence. Use `vagrant provision` to resume after a failed installer; downloads are cached in the guest and existing source data is preserved. Diagnose partial installs rather than deleting the database.

The Windows guest uses native PowerShell for source operations; Python-based comparisons can run on the host after exporting snapshots. Provisioning does not sign the guest into Azure or silently export private VPN keys. Continue with the [lab guide](../../docs/lab-setup.md) for certificates, P2S connectivity and migration. The default guest user/profile should also own the VPN certificate when using the tunnel interactively.

`vagrant halt` stops this VM. `vagrant destroy` deletes its virtual disks, including the source database and guest evidence; copy out the required records before teardown. The Vagrant machine directory and box cache are not committed to Git.

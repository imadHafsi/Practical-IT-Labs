# Understanding Virtualization, VMware and GNS3

## Introduction

While building my LionraForge enterprise IT lab, I started working with VMware Workstation and GNS3.

Before moving on to more complex network configurations, I wanted to understand how these technologies work together, where virtual devices actually run and how they share the resources of my physical computer.

## 1. Understanding Virtualization

Virtualization allows a single physical computer to run multiple independent virtual machines.

Each virtual machine has its own operating system and virtual hardware, including:

- Virtual CPU (vCPU)
- Virtual memory (RAM)
- Virtual disk
- Virtual network adapter
- Virtual BIOS or UEFI

These components ultimately depend on the resources of the physical computer.

For example, a virtual disk created in VMware is normally stored as a file on the host's physical storage, while the virtual CPU uses execution time on the physical processor.

## 2. Understanding Hypervisors

A hypervisor is responsible for creating and running virtual machines, managing their resources and maintaining isolation between them.

There are two common categories of hypervisors.

| Type | Description | Examples |
|---|---|---|
| Type 1 — Bare metal | Runs directly on the hardware or operates beneath the management operating system | VMware ESXi, Microsoft Hyper-V |
| Type 2 — Hosted | Runs within an existing host operating system | VMware Workstation, VirtualBox |

```mermaid
flowchart TD
    subgraph T1["Type 1 Hypervisor"]
        A1["Virtual Machines"] --> B1["Hypervisor"]
        B1 --> C1["Physical Hardware"]
    end

    subgraph T2["Type 2 Hypervisor"]
        A2["Virtual Machines"] --> B2["Hypervisor"]
        B2 --> C2["Host Operating System"]
        C2 --> D2["Physical Hardware"]
    end
```

I use VMware Workstation on Windows because it allows me to build my lab without replacing my existing operating system.

## 3. VMware Virtual Networking

Virtual machines need network connections just like physical computers.

VMware provides virtual networks that connect virtual machines to each other, the host and external networks.

| Default network | Mode | Purpose |
|---|---|---|
| VMnet0 | Bridged | Connects virtual machines to the physical network |
| VMnet1 | Host-only | Provides private communication between the host and connected virtual machines |
| VMnet8 | NAT | Provides external network access through network address translation |

### Bridged Networking

The virtual machine connects to the same physical network as the host and can obtain its own IP address on that network.

```text
Physical Network
       |
       +--- Physical Host
       |
       +--- Virtual Machine
```

### NAT Networking

The virtual machine belongs to a private virtual network. VMware translates outgoing traffic through the host's external network connection.

```text
Virtual Machine
       |
Private VMnet8 Network
       |
    VMware NAT
       |
External Network
```

External devices generally cannot initiate connections to the virtual machine through NAT without additional configuration.

### Host-only Networking

The virtual machine communicates with the host and other virtual machines connected to the same host-only network.

```text
Virtual Machine 1
       |
Virtual Switch — VMnet1
       |
       +--- Host
       |
       +--- Virtual Machine 2
```

External network access is not provided by default.

## 4. Understanding GNS3

GNS3 allows me to design and operate network topologies containing routers, switches, firewalls and computers.

Unlike VMware Workstation, which primarily provides virtual computer environments, GNS3 focuses on building and managing interconnected network devices.

GNS3 uses different execution technologies depending on the selected device.

| Technology | Responsibility |
|---|---|
| VPCS | Simulates lightweight computers |
| Built-in Ethernet switch | Provides basic Ethernet switching |
| Dynamips | Emulates supported Cisco router platforms |
| QEMU | Emulates or virtualizes computer hardware |
| KVM | Provides hardware-assisted virtualization on Linux |
| Docker | Runs container-based appliances |
| uBridge | Connects virtual network interfaces |

Not every GNS3 device is a complete virtual machine.

## 5. GNS3 Application vs. GNS3 VM

The GNS3 application provides the graphical interface used to create topologies, connect devices, start appliances and access their consoles.

The GNS3 server manages the execution of those devices.

In my environment, I have two available execution servers:

| Server | Execution environment |
|---|---|
| Aero | Local GNS3 server running on Windows |
| GNS3 VM | Linux-based GNS3 server running inside VMware |

When I add a device to a topology, selecting a server determines where that device actually runs.

```mermaid
flowchart TD
    GUI["GNS3 GUI"] --> CTRL["Local GNS3 Controller"]
    CTRL --> LOCAL["Local Execution Server"]
    CTRL --> VM["GNS3 VM"]

    LOCAL --> D1["Supported Local Devices"]
    VM --> D2["Network Appliances"]
    VM --> D3["VPCS and Virtual Switches"]
```

The GNS3 VM provides a Linux environment with support for additional network appliances and execution technologies.

## 6. How GNS3 Starts the GNS3 VM

When I launch GNS3, its VMware integration can automatically start the GNS3 VM using VMware's command-line utility, vmrun.

```mermaid
sequenceDiagram
    participant G as GNS3
    participant V as VMware Workstation
    participant M as GNS3 VM

    G->>V: Request VM startup through vmrun
    V->>M: Power on virtual machine
    M->>M: Start Linux and GNS3 Server
    G->>M: Establish management connection
    M-->>G: Server ready
```

This explains why VMware Workstation starts the GNS3 VM automatically when I open GNS3.

## 7. Nested Virtualization

Nested virtualization means running a virtual machine inside another virtual machine.

In my environment, VMware Workstation runs the GNS3 VM, which can itself run QEMU-based virtual appliances.

```text
Physical Computer
└── Windows
    └── VMware Workstation
        └── GNS3 VM (Linux)
            └── QEMU / KVM
                ├── Virtual Router
                ├── Virtual Switch
                └── Virtual Firewall
```

Intel VT-x and AMD-V provide hardware-assisted virtualization capabilities.

By exposing these capabilities to the GNS3 VM, VMware allows compatible appliances to benefit from KVM acceleration.

QEMU provides virtual hardware, while KVM enables hardware-assisted execution.

Lightweight devices such as VPCS do not require nested virtualization.

## 8. Connecting VMware and GNS3

Virtual machines running directly in VMware can communicate with devices running inside GNS3.

One approach is to connect a VMware virtual network to a GNS3 topology using a Cloud node on the appropriate execution server.

```mermaid
flowchart TD
    R["GNS3 Router"] --- S["GNS3 Switch"]
    S --- C["GNS3 Cloud Node"]
    C --- N["VMware Virtual Network"]
    N --- V1["Windows Server"]
    N --- V2["Linux Server"]
```

The Cloud node provides access to a network interface. It does not necessarily represent an internet or cloud computing service.

This integration makes it possible to combine full operating systems with virtual enterprise networking equipment.

## 9. Practical Observations

During the LionraForge foundation lab, I verified the following:

- VMware successfully ran an Ubuntu Server virtual machine.
- Ubuntu detected VMware as its virtualization platform.
- VMware host-only networking supported bidirectional communication after a firewall configuration change.
- GNS3 successfully started the GNS3 VM through VMware.
- The GNS3 VM reported KVM support as available.
- Two VPCS endpoints successfully communicated through a virtual Ethernet switch.

These tests confirmed that my initial lab environment was functional.

Advanced KVM-based appliance execution and VMware-to-GNS3 enterprise network integration will be tested separately.

## Related Project

[**LionraForge**](https://github.com/imadHafsi/LionraForge) — My enterprise IT infrastructure and cybersecurity lab, where I apply these virtualization and networking concepts.

## References

- [GNS3 Documentation](https://docs.gns3.com/)
- [Broadcom Support Portal](https://support.broadcom.com/)
- [QEMU Documentation](https://www.qemu.org/docs/master/)
- [Linux KVM](https://www.linux-kvm.org/)

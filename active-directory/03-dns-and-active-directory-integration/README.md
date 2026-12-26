# 03. DNS and Active Directory Integration

I could ask DC01 for its own address and get the right answer. At the top of the same result, Windows described the server as `UnKnown`. Both lines referred to `192.168.100.11`. I kept that result because it gave me two questions to work through. **How did Windows find a domain controller, and why could it find the address of a computer without being able to look up its name from that address?**

I used the Windows Server 2025 VM I had promoted in the previous exercise. DC01 was the first writable domain controller and DNS server for `lab.test` on the host-only network `192.168.100.0/24`. I used DNS Manager to inspect the records and Windows PowerShell to compare the answers I received before and after each change.

[Follow the lab with 29 screenshots](practical-walkthrough.md) · [Review the questions and worked examples](quick-reference.md)

## The three stages at a glance

I started with the records Windows had registered during promotion. I then changed a few records of my own so I could see what depended on them without disturbing the domain.

| Question I wanted to answer | What I checked | What I found |
|---|---|---|
| How does Windows find a controller for `lab.test`? | A and SRV records, then DC Locator | Windows selected DC01 and reported its site and capabilities. |
| Why did `nslookup` display an unknown server? | The reverse zone and the pointer for `192.168.100.11` | The first reverse request timed out. Once the pointer was present, the same request returned `DC01.lab.test`. |
| Which address does a computer use after I edit a record? | The local cache, a normal lookup and a direct server query | I found the previous address in the cache. A later check showed the new address before I cleared anything. |

## Stage 1. Finding DC01 from the domain name

When I configured the network adapter in the previous exercise, I entered `192.168.100.11` as the preferred DNS server. That setting answered one question for Windows. Where should I send a DNS query? A computer joining `lab.test` still needs to discover which server can provide directory services for that domain.

### Why did promotion create two forward lookup zones?

Under **Forward Lookup Zones**, I found `lab.test` and `_msdcs.lab.test`. Both properties pages said that the data was stored in Active Directory. I had to read the replication setting to see the difference.

| Zone | What I found there | Where I would expect the data to replicate |
|---|---|---|
| `lab.test` | The address of DC01, records at the root of the zone and service folders | DNS servers on participating controllers in this domain |
| `_msdcs.lab.test` | Records used to locate controllers, global catalogues and the PDC emulator | DNS servers on participating controllers throughout this forest |

With just DC01, the two settings cover the same machine. Suppose I added a writable DC running DNS to `hr.lab.test` in this forest. Under these settings I would expect it to receive the forest-wide zone. Hosting DNS in the child domain alone would give it no replica of the parent's domain-scoped zone. It could still obtain an answer by querying a server that hosts that zone.

I also found **Secure only** on both pages. A dynamic update has to come from an authenticated identity with permission to make that change. Joining a computer to the domain does not give it permission to overwrite every record.

I connected this to the two types of replication I had studied during deployment. Active Directory replicates the integrated zone data. DFS Replication keeps the contents of SYSVOL in sync. I could inspect the scope here. Measuring replication would require another controller.

### Why were there two A records with the same address?

In `lab.test` I saw one A record against `(same as parent folder)` and another against `dc01`. The first belonged to `lab.test` itself, often called the zone apex. The second belonged to `dc01.lab.test`. Each returned `192.168.100.11`.

I initially expected one of those records to keep both names working if I removed the other. The part I had missed was that an address lookup starts with a specific name. If I removed the only A record for `dc01.lab.test`, the parent address would still answer for `lab.test`. The host would have no IPv4 answer of its own unless another source supplied one.

To see what a real dependency looked like, I created `labhost.lab.test` and gave it the alias `intranet.lab.test`. I used an example address so I could change it freely. No VM was running at that address.

| What I changed | A record for labhost | CNAME target for intranet | IPv4 address returned through intranet |
|---|---|---|---|
| I created both records | 192.0.2.10 | labhost.lab.test | 192.0.2.10 |
| I edited only the A record | 192.0.2.20 | labhost.lab.test | 192.0.2.20 |
| I deleted the A record | Absent | labhost.lab.test | None |

The final query was the most useful. I could still ask for the CNAME and read its target. When I asked for an address, there was no longer an A record at the end of that lookup. If I encountered this on a support call, I would check the target before recreating the alias.

### What does a domain join need beyond a successful ping?

If I type `ping DC01`, I have already supplied the server name. A reply tells me that the name resolved to an address and an ICMP reply arrived. When I enter only `lab.test` in the domain join dialogue, Windows has to find a suitable controller.

I opened **_msdcs.lab.test → dc → _tcp** and found the following service location records.

| Service | Protocol | Priority | Weight | Port | Host offering the service |
|---|---|---:|---:|---:|---|
| LDAP | TCP | 0 | 100 | 389 | dc01.lab.test |
| Kerberos | TCP | 0 | 100 | 88 | dc01.lab.test |

I read `_ldap._tcp.dc._msdcs.lab.test` from left to right. I wanted LDAP over TCP, offered by a domain controller for `lab.test`. The SRV record gave me a host name and a port. The A record supplied the IPv4 address. Both appeared in the output.

### Which controller did Windows select?

I ran `nltest /dsgetdc:lab.test /force`. I supplied the domain name and asked Windows to repeat discovery. The result identified `DC01.lab.test` at `192.168.100.11`. Both site fields read `Default-First-Site-Name`. I ran this on the controller itself, so I still need a separate workstation to test discovery across the virtual network.

The domain and forest names matched because I had created the first domain in a new forest. The domain GUID identified `lab.test`. A second controller for the same domain would report that GUID while having its own computer object GUID.

## Stage 2. Looking up the address in reverse

The first few lines of my earlier `nslookup` results described the DNS server I had asked. The lines below described the answer to my question. That explained how I could see `Server: UnKnown` above a correct answer for `dc01.lab.test`.

### Why did I type the same address twice?

I used `nslookup 192.168.100.11 192.168.100.11`. The first address was the one I wanted to identify. The second selected the DNS server. Both happened to be DC01.

That request timed out. I checked **Reverse Lookup Zones** and found no local zone for the lab subnet. For a /24 network I entered `192.168.100` in the wizard. Windows reversed the three network octets and added `in-addr.arpa`. The last octet, `11`, identified the host within the zone.

| Part of the lookup | Value on DC01 |
|---|---|
| Reverse zone | `100.168.192.in-addr.arpa` |
| Full name queried for the pointer | `11.100.168.192.in-addr.arpa` |
| PTR target | `DC01.lab.test.` |

The first view of the zone contained only SOA and NS. When I repeated the lookup later, the server and answer sections both named DC01. I found the pointer in DNS Manager without having created it manually. I did not capture the registration request, so I cannot identify the process that added it or explain the precise timing of the earlier timeout.

## Stage 3. Following an address into the client cache

I used `cachetest.lab.test` to answer a support question. If I correct a record on the DNS server, what evidence would tell me that a computer still has the old address?

I enabled **View → Advanced** and found a time to live (TTL) of one hour on the record. The value in DNS Manager was the lifetime supplied with a fresh answer. The value on the client was the time remaining on its own copy. I watched it fall from 3,600 to 3,578 and then 3,559 seconds.

### Did I have to clear the cache to see the new address?

I expected the old address to remain until the timer expired. After I changed the record, `-CacheOnly` still returned `192.0.2.10` with 2,928 seconds remaining. My next ordinary lookup returned `192.0.2.20` with 3,600 seconds. I checked the local cache again and found the new address there too.

That sequence changed how I interpreted the result. The old address had been present, but I could no longer reproduce the mismatch by the time I ran `ipconfig /flushdns`. I used the flush to demonstrate a separate point. The entry disappeared locally, a new lookup succeeded, and the next cache check showed 3,591 seconds remaining.

## How the services work together

| Component | How I used it in this exercise |
|---|---|
| DNS Client | I inspected the answers held locally on DC01. A computer running DNS Server can also act as a DNS client. |
| DNS Server | I asked the server at `192.168.100.11` for records in the zones it hosts. |
| Netlogon and DC Locator | Netlogon registers locator records. During discovery Windows can query DNS and contact candidates using an LDAP ping over UDP 389. |
| LDAP | The TCP 389 advertisement told me where a directory client could send LDAP requests. |
| Kerberos Key Distribution Center | The TCP 88 advertisement identified the host offering Kerberos. The KDC issues tickets used during authentication. |

## What I can demonstrate from this build

I can trace a domain name to a controller, explain why the same server appeared as unknown in an earlier lookup and distinguish a cached answer from the active DNS record. I removed the three temporary names, cleared the local resolver cache and retained the reverse zone.

The next exercise is to configure DNS on a Windows workstation, repeat discovery from that computer and join it to `lab.test`.

[Step-by-step evidence](practical-walkthrough.md) · [Worked examples and revision questions](quick-reference.md)

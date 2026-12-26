# Following DNS queries on DC01

[Lab overview](README.md) · [Quick reference](quick-reference.md)

I started with DC01 running Windows Server 2025 and hosting DNS for `lab.test`. I signed in with administrative access and used the DNS console and Windows PowerShell on the same VM. A reader starting with an existing domain can substitute the local DNS server address and domain name throughout.

**How I used this guide.** I captured the original answers before editing anything. I used three temporary names and reserved example addresses so I could change and delete records without touching the records used by Active Directory. Before repeating the exercise, check that the names are available in your own lab.

| Checkpoint | What to capture before continuing |
|---|---|
| Before changing the forward zone | Replication scopes, update settings and current answers |
| Before deleting the temporary host | The alias target and the address returned through it |
| Before creating the reverse zone | The original reverse query and the list of zones |
| Before flushing the cache | The local entry, its remaining TTL and the direct server answer |

## Stage 1. Find DC01 from the domain name

### Compare the two zone properties

I opened **Server Manager → Tools → DNS**, expanded **DC01 → Forward Lookup Zones** and located the two zones created during promotion.

![Forward zones and service folders](evidence/01-dns-zones/01-zones.webp)

I opened **Properties → General** on `lab.test`. I read the replication field and checked where the data was stored.

![Domain-wide scope and secure updates](evidence/01-dns-zones/02-domain-scope.webp)

I repeated the check on `_msdcs.lab.test`. Both zones were running and integrated with Active Directory. On the second page the replication field referred to the forest.

![Forest-wide scope on the locator zone](evidence/01-dns-zones/03-forest-scope.webp)

| Property | Why I checked it |
|---|---|
| Type | Active Directory integration explains how another participating DNS server could receive the data. |
| Replication | A DNS server joining a different domain in this forest would be in scope for the forest-wide zone. |
| Dynamic updates | Both pages showed Secure only. The warning about nonsecure updates describes the risk of choosing that option. |

### Read the records at the root of lab.test

I selected **lab.test** and read the **Name**, **Type** and **Data** columns together. Three rows shared the label `(same as parent folder)`. Their types told me which question each row answered.

![The root of lab.test and the separate dc01 host](evidence/02-dns-resource-records/01-apex-records.webp)

```powershell
nslookup -type=A lab.test 192.168.100.11
nslookup -type=A dc01.lab.test 192.168.100.11
nslookup -type=NS lab.test 192.168.100.11
nslookup -type=SOA lab.test 192.168.100.11
```

I specified DC01 as the responding server in each command. I kept the first few lines of the output because I wanted to investigate the repeated timeout later.

![A, NS and SOA results before reverse DNS configuration](evidence/02-dns-resource-records/02-forward-queries.webp)

| Result | How I read it |
|---|---|
| A for `lab.test` | The root of the zone had its own IPv4 address. |
| A for `dc01.lab.test` | A separate host record returned the same address. |
| NS | DC01 was listed as an authoritative name server for this zone. |
| SOA | I saw serial 21 and the contact `hostmaster.lab.test.`, which represents `hostmaster@lab.test`. |
| Refresh, retry and expire | These were 900, 600 and 86,400 seconds. They govern conventional secondary zone maintenance. I would check AD replication separately. |

### Change one address and follow the alias

I right-clicked **lab.test → New Host (A or AAAA)**. I entered `labhost` and `192.0.2.10`, left the associated PTR option clear and selected **Add Host**.

![The temporary labhost A record](evidence/03-a-and-cname-experiments/01-host-properties.webp)

```powershell
nslookup -type=A labhost.lab.test 192.168.100.11
```

The server returned the configured address even though I had never deployed a computer there. A correct DNS answer alone gives me no evidence of host reachability.

![Address returned for the example host](evidence/03-a-and-cname-experiments/02-host-query.png)

I selected **New Alias (CNAME)** in the same zone, entered `intranet` as the alias and `labhost.lab.test.` as the fully qualified target. I asked for the target first and the final IPv4 address second.

```powershell
nslookup -type=CNAME intranet.lab.test 192.168.100.11
nslookup -type=A intranet.lab.test 192.168.100.11
```

![Canonical name, alias and original address](evidence/03-a-and-cname-experiments/03-alias-query.png)

I opened **labhost → Properties**, changed the last octet from 10 to 20 and applied the change. I left the alias untouched. I used these same three queries after the edit and again after deleting the target.

```powershell
nslookup -type=A labhost.lab.test 192.168.100.11
nslookup -type=CNAME intranet.lab.test 192.168.100.11
nslookup -type=A intranet.lab.test 192.168.100.11
```

![The alias follows the change to 192.0.2.20](evidence/03-a-and-cname-experiments/04-address-change.png)

I deleted only the **labhost** A record. The direct host query reported **Non-existent domain**. The address lookup through the alias displayed a name without an IPv4 address.

![The host name no longer exists and the alias gives no address](evidence/03-a-and-cname-experiments/05-missing-host.png)

I still needed to establish whether the alias itself existed. The last line of the CNAME query answered that question.

![The CNAME still points to labhost after deletion](evidence/03-a-and-cname-experiments/06-dangling-alias.png)

I removed the temporary `intranet` alias. For a live service I would check whether the owner wanted the target restored or the alias redirected before making that decision.

### Read the service location records

I opened **Forward Lookup Zones → _msdcs.lab.test → dc → _tcp**. The **Data** column gave me three numbers followed by a host name.

![Domain controller service records](evidence/04-srv-records/01-srv-list.webp)

I opened each record and matched the numbers to **Priority**, **Weight** and **Port number**. I left all fields unchanged.

![Kerberos on TCP 88](evidence/04-srv-records/02-kerberos.webp)

![LDAP on TCP 389](evidence/04-srv-records/03-ldap.webp)

I combined the service name, protocol and domain fields to form each query.

```powershell
nslookup -type=SRV _ldap._tcp.dc._msdcs.lab.test 192.168.100.11
nslookup -type=SRV _kerberos._tcp.dc._msdcs.lab.test 192.168.100.11
```

![SRV answers with the target host address](evidence/04-srv-records/04-srv-queries.png)

Both queries returned priority 0, weight 100 and `dc01.lab.test`. I read the port from each SRV result and the IPv4 address from the separate address line. The address can be supplied as additional DNS data. I did not capture packets to count network requests.

### Ask Windows to discover a controller

```powershell
nltest /dsgetdc:lab.test /force
```

I used `/force` to request fresh controller discovery. It did not clear the Windows DNS client cache.

![Successful discovery from DC01](evidence/05-domain-controller-discovery/01-dc-locator.webp)

| Field | What I learned from the result |
|---|---|
| DC and Address | Windows returned DC01 and the address I had checked earlier. |
| Dom Guid | This value identifies the domain. Another DC for the same domain would report the same value. |
| Dom Name and Forest Name | Both were `lab.test` because I was querying the forest root domain. |
| DC Site Name and Our Site Name | The selected controller and the requesting computer were in the same default site. |
| GC, KDC and WRITABLE | The controller advertised a global catalogue, Kerberos ticket services and a writable directory. |

## Stage 2. Identify the DNS server by its address

### Capture the failure before adding a zone

I selected **Reverse Lookup Zones**. I could see no reverse zone for `192.168.100.0/24`.

![Reverse lookup view before configuration](evidence/06-reverse-dns/01-before-zone.webp)

```powershell
nslookup 192.168.100.11 192.168.100.11
```

The first attempt to display the server name timed out. The requested reverse lookup also timed out. A timeout tells me that an answer did not arrive in time. Earlier, deleting `labhost` had produced an explicit negative answer.

![Reverse query before I created the zone](evidence/06-reverse-dns/02-timeout.png)

### Select the network portion of the address

I opened **Reverse Lookup Zones → New Zone**. These are the choices for reproducing this setup on a writable DC in the lab.

| Wizard page | Selection | Reason |
|---|---|---|
| Zone Type | Primary zone, stored in Active Directory | I wanted a writable, integrated zone. |
| Replication Scope | DNS servers on domain controllers in this domain | The reverse data serves this lab domain. |
| Reverse Lookup Zone | IPv4 | The server uses an IPv4 address. |
| Network ID | `192.168.100` | The first three octets identify the /24. |
| Dynamic Update | Allow only secure dynamic updates | Updates require an authorised identity. |

I left the fourth octet empty. The wizard displayed `100.168.192.in-addr.arpa` before I continued.

![The wizard generates the reverse zone name](evidence/06-reverse-dns/03-network-id.png)

After selecting **Finish**, I opened the zone. It contained SOA and NS records. I saved this view because creating a zone and registering a host in it are separate events.

![Initial reverse zone showing SOA and NS only](evidence/06-reverse-dns/04-initial-records.webp)

### Repeat the exact query

I repeated the command from the start of this stage. This time both the server description and the requested answer showed `DC01.lab.test`.

![The same command now returns the server name](evidence/06-reverse-dns/05-reverse-success.png)

I refreshed the zone and opened the pointer. The owner name began with `11`. Its target was the computer's full name, even though the domain root shared that address.

![The full reverse owner name and PTR target](evidence/06-reverse-dns/06-pointer.webp)

I did not add this pointer manually. If it is missing when repeating the lab, check the zone and refresh the view first. In this /24 zone, **New Pointer (PTR)** can supply host 11 and target `dc01.lab.test.` if manual registration is appropriate.

## Stage 3. Compare the client cache with the server

### Record the starting TTL

I enabled **View → Advanced** in DNS Manager, created `cachetest` in `lab.test` at `192.0.2.10` and opened its properties. I left the PTR option clear. The time field showed zero days, one hour, zero minutes and zero seconds.

![The configured lifetime of the test record](evidence/07-dns-cache-and-ttl/01-ttl-settings.webp)

```powershell
Resolve-DnsName cachetest.lab.test -Type A
Resolve-DnsName cachetest.lab.test -Type A -CacheOnly
# Wait about 20 seconds before repeating the cache-only query.
Resolve-DnsName cachetest.lab.test -Type A -CacheOnly
```

![The remaining TTL falls from 3600 to 3578 and 3559](evidence/07-dns-cache-and-ttl/02-countdown.png)

I saw 41 seconds of elapsed cache time. Reading the local copy a second time had not reset its lifetime.

### Edit the address while the client still has a copy

I opened **cachetest → Properties**, replaced `192.0.2.10` with `192.0.2.20` and left the TTL unchanged. Before flushing anything, I ran the cache-only check first.

```powershell
Resolve-DnsName cachetest.lab.test -Type A -CacheOnly
Resolve-DnsName cachetest.lab.test -Type A
```

![The two consecutive answers differ](evidence/07-dns-cache-and-ttl/03-different-answers.png)

The first result showed the old address with 2,928 seconds left. I expected the second command to use that same copy. It returned the new address with a full hour instead. I checked the local entry again before drawing a conclusion.

```powershell
Get-DnsClientCache -Entry cachetest.lab.test
nslookup cachetest.lab.test 192.168.100.11
Resolve-DnsName cachetest.lab.test -Type A -CacheOnly
```

![Cache and server agree before the manual flush](evidence/07-dns-cache-and-ttl/04-refreshed-cache.png)

All three checks now returned `192.0.2.20`. The two local readings were 3,162 and 3,138 seconds. The output establishes when I observed the change. It does not identify which process refreshed the entry.

### Remove and repopulate the local entry

The next command clears the entire DNS client cache on the computer running it. I used it on the lab VM after recording the existing entry.

```powershell
ipconfig /flushdns
Get-DnsClientCache -Entry cachetest.lab.test
Resolve-DnsName cachetest.lab.test -Type A -CacheOnly
Resolve-DnsName cachetest.lab.test -Type A
Get-DnsClientCache -Entry cachetest.lab.test
```

![Cache removal, two expected misses and a new cached answer](evidence/07-dns-cache-and-ttl/05-flush-and-repopulate.webp)

| Observation | Interpretation |
|---|---|
| No matching cache object | The local entry was gone. |
| DNS record does not exist with `-CacheOnly` | The command was restricted to the local cache. |
| Normal lookup returned 192.0.2.20 with TTL 3600 | The address was still available from DNS. |
| The final entry showed TTL 3591 | Windows had stored the answer again. |

## After the tests. Restore the lab

I deleted the temporary `cachetest` A record and cleared the local resolver cache one last time.

![Final resolver cache flush](evidence/08-cleanup/01-final-flush.png)

I checked the root of `lab.test`. The temporary names were gone. Both original A records, the SOA and NS remained visible. I kept the reverse zone and its pointer for the workstation exercise.

![Final forward zone and retained reverse zone](evidence/08-cleanup/02-clean-zone.webp)

### Read the evidence as a sequence

I would begin with [the first successful address queries](evidence/02-dns-resource-records/02-forward-queries.webp), compare them with [the failed reverse lookup](evidence/06-reverse-dns/02-timeout.png) and then read [the successful reverse result](evidence/06-reverse-dns/05-reverse-success.png). For the cache experiment, I would compare [the two different answers](evidence/07-dns-cache-and-ttl/03-different-answers.png) with [the cache before the flush](evidence/07-dns-cache-and-ttl/04-refreshed-cache.png). That order matters when deciding which action actually resolved a symptom.

[Return to the explanation](README.md) · [Test my understanding](quick-reference.md)

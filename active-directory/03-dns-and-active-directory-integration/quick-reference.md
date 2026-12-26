# DNS and Active Directory revision guide

[Overview](README.md) · [Practical walkthrough](practical-walkthrough.md)

## Identify the problem from the evidence

I use these short cases for revision. I try to identify which question the command answered before expanding the explanation.

<details>
<summary>1. I see Server UnKnown and a correct A record in the same result. Did the lookup fail?</summary>

**The address query succeeded.** I read the server description and the requested answer separately. Windows knew which IP address to ask, but it could not display a name for that server. I would test the reverse lookup for the server address before changing a working A record.

</details>

<details>
<summary>2. Both lab.test and dc01.lab.test point to the same IP. If I delete the host A record, will both names still work?</summary>

**Only the root A record remains.** Assuming no cache, alternative records or automatic registration, the host lookup has no IPv4 answer. The host does not inherit the address of the zone root. An NS record naming DC01 still needs a way to resolve that name.

</details>

<details>
<summary>3. The CNAME query returns labhost.lab.test. Why can I still have no address for intranet?</summary>

**I need to follow the target.** I deleted the A record for labhost but kept the alias. DNS still knew which name to follow. Restoring a valid A record at that target would let the alias resolve again once any negative cache entry expired.

</details>

<details>
<summary>4. A computer can ping DC01 by name. Can I conclude that it can join lab.test?</summary>

**I have established name resolution and an ICMP reply.** I would query the LDAP SRV record for the domain and use DC Locator on the computer that needs to join. I would still need a working path to the required services and permission to join the computer.

</details>

<details>
<summary>5. I used CacheOnly and got DNS record does not exist. Should I recreate the A record?</summary>

**I would check the server first.** After I flushed the local resolver, the cache-only query failed. An ordinary query returned the configured address and repopulated the cache. Creating another record would have been unnecessary.

</details>

## Choose the record that answers the question

| What I know | What I need | Record | Example |
|---|---|---|---|
| A host name | Its IPv4 address | A | dc01.lab.test → 192.168.100.11 |
| An alias | The target name | CNAME | intranet → labhost |
| An IPv4 address | The registered name | PTR | 192.168.100.11 → DC01.lab.test |
| A zone | An authoritative name server | NS | lab.test → dc01.lab.test |
| A zone | Its serial and administrative settings | SOA | I observed serial 21 on lab.test. |
| A service and domain | A target host and port | SRV | LDAP → dc01.lab.test on TCP 389 |

### Worked example using two names and one address

Suppose I host an internal portal and a helpdesk site on WEB01. I give `portal` and `helpdesk` separate aliases pointing to `web01.lab.test`. When WEB01 changes address, I update one A record. If the helpdesk later moves to WEB02, I change only the helpdesk alias. The web service and its certificate must also support the name users enter.

The comparison I make is between an alias and a second independent A record. If I gave all three names independent A records, an address change on WEB01 would leave the others pointing to their previous addresses.

## Recall the zone decisions

| Situation | My choice or expected result |
|---|---|
| Store zone data with the directory | AD-integrated primary zone |
| Limit ordinary dynamic updates to authorised identities | Secure only |
| Add another participating DNS DC in lab.test | Both existing forward zones are in scope. |
| Add a DNS DC in hr.lab.test | The forest-wide zone is in scope. The parent's domain-scoped replica is outside the default scope for that child DC. |
| Add CLIENT01 at 192.168.100.21 | Use owner 21 in the existing /24 reverse zone. |
| Add a separate 192.168.200.0/24 reverse zone | Enter `192.168.200`. The wizard generates `200.168.192.in-addr.arpa`. |

### Worked example using the same forest

I imagine DC01 in Dublin and DC02 in Limerick, both serving `company.test`. If a workstation reports **Our Site Name = Limerick** and **DC Site Name = Dublin**, I know where Windows placed the workstation and which site supplied its controller. I do not yet know why it selected Dublin.

I would inspect the local site's locator records, check whether DC02 was available and confirm the subnet mapping. The two DCs share the same domain GUID and domain SID. Each computer object has its own GUID.

## Read the service records and controller flags

I read `_ldap._tcp.dc._msdcs.lab.test` as a request for LDAP over TCP on a domain controller for `lab.test`. The answer `[0][100][389] dc01.lab.test.` gives priority, weight, port and host in that order.

| Field or flag | What I look for |
|---|---|
| DC and Address | The controller Windows selected and its address |
| Dom Name and Forest Name | Whether I queried the forest root or a different domain |
| GC | The controller hosts a global catalogue. |
| KDC | It provides the Kerberos Key Distribution Center. |
| DS and LDAP | It provides directory services and supports LDAP. |
| WRITABLE | It accepts authorised directory changes. |
| PDC | It holds the PDC emulator role. |
| TIMESERV and GTIMESERV | It advertises time service and a reliable time source. |
| CLOSE_SITE | The discovered controller is in the client's site. |
| DNS_DC, DNS_DOMAIN and DNS_FOREST | The returned names use DNS format. I check the DNS Server role separately. |

### Worked example using priority and weight

These are practice values for one SRV query. My lab had only DC01.

| Target | Priority | Weight |
|---|---:|---:|
| DC01 | 0 | 80 |
| DC02 | 0 | 20 |
| DC03 | 10 | 100 |

<details>
<summary>6. Which target is most likely to be tried first? What happens if DC01 is unavailable?</summary>

I first compare the priority numbers. DC01 and DC02 share the lowest value. Within that pair the relative weights favour DC01 by about four to one. If DC01 is unavailable, DC02 still has a better priority than DC03. If neither can be reached, DC03 is the remaining candidate. These figures do not predict the exact distribution of user sign-ins.

</details>

## Read-only command reminders

I use the temporary names only while those records exist. For a standard check after cleanup I use DC01.

```powershell
# Compare host and reverse resolution.
nslookup -type=A dc01.lab.test 192.168.100.11
nslookup 192.168.100.11 192.168.100.11

# Inspect zone authority.
nslookup -type=NS lab.test 192.168.100.11
nslookup -type=SOA lab.test 192.168.100.11

# Find the advertised services and ask Windows to select a DC.
nslookup -type=SRV _ldap._tcp.dc._msdcs.lab.test 192.168.100.11
nslookup -type=SRV _kerberos._tcp.dc._msdcs.lab.test 192.168.100.11
nltest /dsgetdc:lab.test /force

# Inspect an existing local copy before requesting a fresh answer.
Get-DnsClientCache -Entry dc01.lab.test
Resolve-DnsName dc01.lab.test -Type A -CacheOnly
```

I use `ipconfig /flushdns` separately because it clears the entire local resolver cache. I capture the old answer first.

## Common terms I keep separate

| Terms | How I distinguish them |
|---|---|
| Timeout and NXDOMAIN | A timeout means no timely answer. NXDOMAIN is an answer reporting that the queried name does not exist. |
| NXDOMAIN and NODATA | An existing name can lack the requested record type. That case is NODATA. |
| TTL and scavenging | TTL limits cache reuse. Scavenging can remove eligible stale records from a zone. |
| DNS TTL and IP TTL | DNS TTL counts seconds. IPv4 TTL is reduced as routers forward a packet. |
| DNS client and DNS server cache | I cleared the resolver on the computer running the command. The service hosting the zone kept its data. |
| LDAP and LDAP ping | My LDAP SRV query advertised TCP 389. DC Locator can use UDP 389 to obtain controller information. |
| DNS and Kerberos | DNS locates a service. The KDC issues Kerberos tickets. |

## Questions that connect the concepts

<details>
<summary>7. A one-hour answer has been cached for 15 minutes. How much time remains?</summary>

I subtract 900 seconds from 3,600. The remaining 2,700 seconds equal 45 minutes if the entry has not been refreshed or evicted. Expiry does not delete the original A record. The next request can trigger another lookup.

</details>

<details>
<summary>8. Did flushing the cache correct the old address in my experiment?</summary>

**The new address was already cached.** My earlier cache-only result showed `192.0.2.10` with 2,928 seconds left. The later cache inspection showed `192.0.2.20` with 3,162 seconds left. I had not yet run the flush. The flush demonstrated removal and repopulation.

</details>

### Three support situations I reviewed

<details>
<summary>9. Only Ahmed cannot reach a file server by name. DNS returns .60 and his local cache holds .50. What do I change?</summary>

I confirm the intended address and capture both answers on Ahmed's computer. If .60 is correct, I clear the resolver cache on that computer, resolve the name again and ask Ahmed to reopen the share by its usual name. I leave the server record and DNS service alone.

</details>

<details>
<summary>10. A workstation gets an LDAP SRV answer but DC Locator fails. Where do I start?</summary>

I resolve the target host from the affected workstation, check that it uses the intended DNS service and investigate reachability to the controller. A firewall blocking LDAP ping, a stale target or an unavailable controller could explain the difference. A successful query for the SRV record alone cannot distinguish them.

</details>

<details>
<summary>11. I created a reverse zone and see only SOA and NS. Should the host name already appear?</summary>

I check the pointer for that host. Creating the zone gives the record somewhere to live. My first view contained only SOA and NS. Later I found the pointer for host 11 and verified the answer. I would avoid adding a duplicate if registration had already occurred.

</details>

## Microsoft references

- [How Windows locates domain controllers](https://learn.microsoft.com/en-us/windows-server/identity/ad-ds/manage/dc-locator)
- [Domain controller information and flags](https://learn.microsoft.com/en-us/windows/win32/api/dsgetdc/ns-dsgetdc-domain_controller_infow)
- [Reverse lookup zones and PTR records](https://learn.microsoft.com/en-us/windows-server/networking/dns/reverse-lookup)
- [Dynamic DNS updates](https://learn.microsoft.com/en-us/windows-server/networking/dns/dynamic-update)
- [Resolve-DnsName and CacheOnly](https://learn.microsoft.com/en-us/powershell/module/dnsclient/resolve-dnsname)

[Return to the explanation](README.md) · [Follow the practical steps](practical-walkthrough.md)

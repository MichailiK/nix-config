"""Syncs zones in Knot with zone files, without touching runtime changes.

Knot keeps the zones only in its journal (`zonefile-load: none`). For every zone,
the differences between the zone file synced last time & the given one are
applied in a single transaction, so records changed at runtime (via knotc or
dynamic updates, e.g. ACME challenges) are kept, unlike with Knot's own
`zonefile-load: difference`, which also removes those.

The SOA (apart from its serial, which Knot increments) is taken from the zone
file, while DNSSEC records are left to Knot.
"""

import argparse
import datetime
import os
import sys
import tempfile

import dns.name
import dns.rdata
import dns.rdataclass
import dns.rdatatype
import dns.zone
import libknot
import libknot.control

# Records Knot manages itself, which aren't synced
MANAGED_TYPES = {
    dns.rdatatype.SOA,
    dns.rdatatype.DNSKEY,
    dns.rdatatype.RRSIG,
    dns.rdatatype.NSEC,
    dns.rdatatype.NSEC3,
    dns.rdatatype.NSEC3PARAM,
    dns.rdatatype.CDS,
    dns.rdatatype.CDNSKEY,
}

# A record: (owner, TTL, rdata). Names & rdata compare in canonical form.
Record = tuple[dns.name.Name, int, dns.rdata.Rdata]


def log(zone: dns.name.Name, message: str) -> None:
    print(f"{zone.to_text(omit_final_dot=True)}: {message}", flush=True)


def record_text(record: Record) -> str:
    owner, ttl, rdata = record
    return f"{owner} {ttl} {dns.rdatatype.to_text(rdata.rdtype)} {rdata.to_text()}"


def read_zone_file(origin: dns.name.Name, path: str) -> dns.zone.Zone:
    return dns.zone.from_file(path, origin=origin, relativize=False)


def file_records(zone: dns.zone.Zone) -> set[Record]:
    return {
        (owner, ttl, rdata)
        for owner, ttl, rdata in zone.iterate_rdatas()
        if rdata.rdtype not in MANAGED_TYPES
    }


class Knot:
    def __init__(self, socket: str, library: str | None) -> None:
        libknot.Knot(library)
        self.ctl = libknot.control.KnotCtl()
        self.ctl.connect(socket)
        self.ctl.set_timeout(10_000)  # milliseconds

    def close(self) -> None:
        self.ctl.send(libknot.control.KnotCtlType.END)
        self.ctl.close()

    def command(self, cmd: str, **args) -> dict:
        self.ctl.send_block(cmd=cmd, **args)
        return self.ctl.receive_block()

    def records(self, zone: dns.name.Name) -> list[Record]:
        """The zone's current records, or an empty list for an empty zone."""
        status = self.command("zone-status", zone=zone.to_text()).get(zone.to_text(), {})
        if status.get("serial", "-") in ("-", "none"):
            return []
        contents = self.command("zone-read", zone=zone.to_text())
        records = []
        for owner, types in contents.get(zone.to_text(), {}).items():
            name = dns.name.from_text(owner)
            for rtype, rrset in types.items():
                for data in rrset["data"]:
                    # Knot's names are absolute, keep them so to compare with the zone file's
                    rdata = dns.rdata.from_text(dns.rdataclass.IN, rtype, data, origin=dns.name.root, relativize=False)
                    records.append((name, int(rrset["ttl"]), rdata))
        return records

    def set(self, zone: dns.name.Name, record: Record) -> None:
        owner, ttl, rdata = record
        self.command(
            "zone-set",
            zone=zone.to_text(),
            owner=owner.to_text(),
            ttl=str(ttl),
            rtype=dns.rdatatype.to_text(rdata.rdtype),
            data=rdata.to_text(),
        )

    def unset(self, zone: dns.name.Name, record: Record) -> None:
        owner, _, rdata = record
        self.command(
            "zone-unset",
            zone=zone.to_text(),
            owner=owner.to_text(),
            rtype=dns.rdatatype.to_text(rdata.rdtype),
            data=rdata.to_text(),
        )


def soa_without_serial(rdata: dns.rdata.Rdata) -> tuple:
    return (rdata.mname, rdata.rname, rdata.refresh, rdata.retry, rdata.expire, rdata.minimum)


def sync(knot: Knot, state_dir: str, zone: dns.name.Name, path: str) -> None:
    state = os.path.join(state_dir, zone.to_text(omit_final_dot=True) + ".zone")
    new_zone = read_zone_file(zone, path)
    new = file_records(new_zone)
    new_soa_rrset = new_zone.find_rrset(zone, dns.rdatatype.SOA)
    new_soa = new_soa_rrset[0]

    current = knot.records(zone)
    current_set = {(o, t, r) for o, t, r in current if r.rdtype not in MANAGED_TYPES}
    # Ignore TTLs when checking whether a record exists, as Knot has one TTL per RRset
    current_rdata = {(o, r) for o, _, r in current_set}
    current_soa = next(((t, r) for o, t, r in current if o == zone and r.rdtype == dns.rdatatype.SOA), None)

    # What the zone in Knot was synced from
    if current_soa is None:
        # Empty zone, e.g. on the first start or after /var/lib/knot was lost
        old = set()
    elif os.path.exists(state):
        old = file_records(read_zone_file(zone, state))
    else:
        # Contents from before this was used: everything in Knot was synced
        log(zone, "no synced zone file, comparing with Knot's contents")
        old = current_set

    remove = [r for r in old - new if (r[0], r[2]) in current_rdata]
    add = [r for r in new - old if r not in current_set]
    for r in sorted(old - new, key=record_text):
        if (r[0], r[2]) not in current_rdata:
            log(zone, f"already removed: {record_text(r)}")
    for r in sorted(new - old, key=record_text):
        if r in current_set:
            log(zone, f"already present: {record_text(r)}")

    soa = None
    if current_soa is None:
        # A dateserial (YYYYMMDDnn), higher than any serial used on earlier days
        serial = int(datetime.datetime.now(datetime.UTC).strftime("%Y%m%d00"))
        soa = (new_soa_rrset.ttl, new_soa.replace(serial=serial))
    elif current_soa[0] != new_soa_rrset.ttl or soa_without_serial(current_soa[1]) != soa_without_serial(new_soa):
        # Knot increments the (unchanged) serial on commit
        soa = (new_soa_rrset.ttl, new_soa.replace(serial=current_soa[1].serial))

    if soa is None and not remove and not add:
        log(zone, "up to date")
    else:
        knot.command("zone-begin", zone=zone.to_text())
        try:
            if soa is not None:
                log(zone, f"SOA {soa[1].to_text()}")
                knot.set(zone, (zone, *soa))
            for r in sorted(remove, key=record_text):
                log(zone, f"- {record_text(r)}")
                knot.unset(zone, r)
            for r in sorted(add, key=record_text):
                log(zone, f"+ {record_text(r)}")
                knot.set(zone, r)
            knot.command("zone-commit", zone=zone.to_text())
        except BaseException:
            knot.command("zone-abort", zone=zone.to_text())
            raise
        serial = next(r.serial for o, _, r in knot.records(zone) if o == zone and r.rdtype == dns.rdatatype.SOA)
        log(zone, f"serial {serial}")

    # Atomically, so a crash never leaves a partial copy
    with tempfile.NamedTemporaryFile("wb", dir=state_dir, delete=False) as f:
        with open(path, "rb") as source:
            f.write(source.read())
    os.replace(f.name, state)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--socket", default="/run/knot/knot.sock")
    parser.add_argument("--libknot", help="path to libknot.so, matching the running Knot")
    parser.add_argument("--state-dir", default=os.environ.get("STATE_DIRECTORY"), required="STATE_DIRECTORY" not in os.environ)
    parser.add_argument("zones", nargs="+", metavar="ZONE=FILE")
    args = parser.parse_args()

    knot = Knot(args.socket, args.libknot)
    failed = False
    try:
        for spec in args.zones:
            name, _, path = spec.partition("=")
            zone = dns.name.from_text(name)
            try:
                sync(knot, args.state_dir, zone, path)
            except Exception as e:
                log(zone, f"failed: {e!r}")
                failed = True
    finally:
        knot.close()
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

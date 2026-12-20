# JSON output

Only `check`, `battery` and `info` accept `--json`. Other commands reject it with exit code 64.
The two reading commands print one versioned object. Missing readings are omitted.
Zero and `false` are real readings. Neither object includes the device name, serial number or IMEI.

## Battery

`flynn battery --json` reports numbers in `percent`, `cycles`, `celsius`, `volts`, `milliamps`,
`designCapacityMAh`, `nominalCapacityMAh` and `estimatedHealthPercent`.
`charging` and `externalPower` are booleans. An unplugged phone at zero charge might return
`{"version":1,"percent":0,"charging":false,"externalPower":false}`.

## Device information

`flynn info --json` reports `model`, `productType`, `system`, `build` and `architecture` as strings,
plus `capacityBytes` and `availableBytes` as numbers. For example, to read the iOS version,
run `flynn info --json | jq -r '.system // "unknown"'`.

## Check results

`flynn check --json` prints one object. Nothing in it identifies the phone.

```json
{
  "version": 1,
  "model": "iPhone 15",
  "system": "27.2.1",
  "date": "2026-12-17T01:10:00Z",
  "results": [
    {
      "id": "BAT-001",
      "name": "Cycle count against rating",
      "category": "Battery",
      "state": "Passed",
      "detected": "212 cycles against a rating of 1,000.",
      "next": "No action needed."
    }
  ]
}
```

The values above are an example, not a real phone.

| Field | Meaning |
|---|---|
| `version` | Changes only when a field is removed or changes meaning |
| `system` | iOS version, missing if the phone did not supply it |
| `id` | Stays the same between releases. Use this, not `name` |
| `state` | One of the states below |
| `detected`, `next` | Sentences for people. Do not read values out of them |

| State | Counts as |
|---|---|
| Passed | Good |
| Minor concern, Investigation required, Failed | A concern. The exit code is 1 |
| Manual verification required, Inconclusive, Not tested, Unsupported, Permission required, Experimental | No result. Never treat these as a pass |

Example: list the concerns with `jq`.

```bash
flynn check --json | jq -r '.results[] | select(.state=="Failed" or .state=="Investigation required" or .state=="Minor concern") | .name'
```

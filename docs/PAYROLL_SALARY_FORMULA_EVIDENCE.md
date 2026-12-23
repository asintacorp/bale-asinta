# BALE — Salary / Payroll Computation Formula (Evidence Copy)

Prepared: 23 December 2026
System: BALE — Billing & Advance Ledger Engine (Asinta Architects)
Repository: asintacorp/bale-asinta
Branch / base commit: arena/f4f58997-bale-asinta, branched from 9a8228ddeb864fb685e2da512cd7069cb440d7d9

## Statement

This document states, as implemented in the application code, how a payroll
voucher's gross pay is computed from attendance records, and how net pay is
then derived. It is evidence of the system's formula as implemented. It does
not, by itself, prove that any individual attendance record or pay rate was
correctly entered or agreed.

## Source of truth

| Item | Location |
|---|---|
| Payroll generation | `lib/data/store.tsx` — `createPayrollRun` |
| Day credit per status | `lib/data/store.tsx:1264` |
| Per-date cap at 1.0 day | `lib/data/store.tsx:1260–1265` |
| `effectiveDays` and `hoursTotal` | `lib/data/store.tsx:1267–1271` |
| Gross pay formula | `lib/data/store.tsx:1273` |
| Suggested Bale deduction / net | `lib/data/store.tsx:1288–1296` |
| Gross rounding on save | `lib/data/store.tsx:1339` (`Math.round(gross)`) |
| Attendance hours on entry (8 / 4 / 0) | `app/attendance/page.tsx:106–112` (`statusToHours`) |

## 1. Attendance status to day credit

| Attendance status | Effective days credited | Hours equivalent |
|---|---|---|
| Full day — `present` | 1.0 | 8 hours |
| Half day — `half_day` | 0.5 | 4 hours |
| Absent — `absent` | 0 | 0 hours |
| Approved leave — `leave` | 0 | 0 hours |
| Day off / no attendance record for the date | 0 | 0 hours |

The system has no separate "day off" status. A day off, an absence, and an
approved leave therefore all pay the same: nothing for that date. Dates with
no attendance record pay nothing and are not counted as "absent" in reports.

## 2. Cap: maximum 1.0 day per calendar date

All credits for the same calendar date are summed and then capped at 1.0
effective day, so a worker recorded at two sites on one date is not paid twice
for that date:

- Present + Present = 1.0 day (not 2.0)
- Present + Half day = 1.0 day
- Half day + Half day = 1.0 day

## 3. Gross pay formula

```
effectiveDays = sum of the capped daily credits for the period
hoursTotal    = effectiveDays x 8

Daily-rate worker:   gross_pay = effectiveDays x daily rate
Hourly-rate worker:  gross_pay = hoursTotal    x hourly rate
```

`gross_pay` is then rounded to the nearest whole peso (`Math.round(gross)`).

Pay is driven by attendance **status** only. The `hours_worked` value stored
on an attendance record (8 for a full day, 4 for a half day, 0 otherwise) is
not used in the gross-pay calculation. No overtime, holiday, Sunday, or
allowance premium is applied by the formula.

## 4. Net pay formula

```
suggested Bale (advance) deduction
    = min(outstanding Bale balance,
          min(PHP 1,500, floor(30% of gross_pay)))
    = PHP 0 if there is no outstanding Bale balance, or gross pay is PHP 0

net_pay = max(0, gross_pay - Bale deduction - other_deductions)
```

For a newly generated voucher, `other_deductions` starts at PHP 0. When an
existing draft/reviewed voucher is recalculated, its previously entered
`other_deductions` are retained.

## 5. Eligibility and exclusions

- Only **active** workers with at least one eligible attendance record in the
  selected period receive a voucher. Workers with no records in the period
  are skipped (no PHP 0 payslip is generated).
- Unverified supervisor self-logs (Present / Half day) do not count until a
  Founder verifies them.
- Vouchers already in `approved` or `paid` status are locked: regeneration
  skips them and does not recalculate their amounts.

## 6. Worked example

Worker pay rate: PHP 800 per day. Period: 4 full days, 2 half days,
1 absent, 1 day off.

```
effectiveDays = 4 x 1.0 + 2 x 0.5 + 1 x 0 + 1 x 0 = 5.0 days
hoursTotal    = 5.0 x 8 = 40 hours
gross_pay     = 5.0 x PHP 800 = PHP 4,000
```

The same 5.0 effective days for an hourly worker at PHP 100/hour would be:

```
gross_pay = 40 hours x PHP 100 = PHP 4,000
```

Net pay then follows Section 4, depending on the worker's outstanding Bale
balance and any other deductions.

## 7. What this evidence does and does not prove

This document proves only how the software computes a payroll voucher from
the attendance statuses and pay rates present in the system at generation
time. It does not prove that:

- attendance records were accurately entered or verified;
- the pay rate shown for a worker was agreed with that worker;
- a specific voucher was paid, or in what amount it was actually paid;
- a manual or administrative action outside `createPayrollRun` did not alter
  a record.

For a specific worker and period, the voucher's `days_worked`, `hours_worked`,
`gross_pay`, `bale_deduction`, `other_deductions` and `net_pay` fields, together
with the underlying attendance records and the audit log, should be checked
alongside this formula.

---

Prepared by: ______________________   Date: ______________
Reviewed by (Founder): ______________________   Date: ______________

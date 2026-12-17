# Service screen with graphs: design

Date: 2026-12-17
Status: approved 2026-12-17 (mockup version A, "Life bars")

## Why

The driver wants to see the state of the car's services as graphs, not only as text rows.

## Goals

- Four cards (oil, tyres, air filter, brakes) show the distance left, a coloured bar and an estimated due date.
- Tapping a card shows its interval choices, the last service and "Done today".
- Graphs show distance per week (8 weeks) and service, repair and tyre costs per month (this year).
- Car papers show the days left as bars. Tapping them opens the dates and the reminder setting.

## Not included

- A graph of past services. Only the last one is stored; a history needs a new log.

## Approaches

- **A. Life bars (chosen):** quickest to read in a car.
- **B. Road ahead:** one timeline of services and papers. Better for planning, but busier, and intervals need an extra tap.

## Rules

- The due date uses the average of the last 30 days of saved drives. It is left out until there are 7 days of drives.
- The weekly average leaves out weeks before the oldest saved drive.
- Bars are green, amber (500 km or less, or inside the paper reminder time) or red (overdue), always with words or numbers beside them.
- With no data, each card says what fills it.
- The sums live in `lib/services/service_stats.dart`, without any UI.

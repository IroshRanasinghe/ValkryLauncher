# Expressway entrances: agent log

## Session 1 — 2026-12-15 — Read published interchange lists

**You (dispatching `web-fetch`):**

> I need the complete ordered list of interchanges (entrances/exits) OPEN to traffic on every Sri Lankan expressway, with coordinates if the page gives them and any status notes (under construction, opening dates). Read these pages:
> https://en.wikipedia.org/wiki/Expressways_of_Sri_Lanka
> https://en.wikipedia.org/wiki/E01_expressway_(Sri_Lanka)
> https://en.wikipedia.org/wiki/E02_expressway_(Sri_Lanka)
> https://en.wikipedia.org/wiki/E03_expressway_(Sri_Lanka)
> https://en.wikipedia.org/wiki/Central_Expressway_(Sri_Lanka)
> https://exway.rda.gov.lk/
> https://www.onlanka.com/news/sri-lanka-to-launch-three-expressway-projects-and-open-port-access-highway.html
> Report per expressway: number, name, ordered interchange names exactly as given, what is open vs not, and the source page for each. Include the Port Access Elevated Highway and its opening status. Say plainly where a page gives no list; do not fill gaps from memory.

**`web-fetch`:**

> Summary: none of the seven pages says which interchanges are open to traffic, so per-interchange open status cannot be established from these sources. Only section-level status is given. None gives coordinates. Interchange lists exist only for E01, E02, E03 and the Central Expressway. Everything below is as stated by the pages; the sources conflict in places, and I have flagged those.
>
> URLs read (all HTTP 200, no redirects):
> - https://en.wikipedia.org/wiki/Expressways_of_Sri_Lanka (last edited 2 Dec 2026)
> - https://en.wikipedia.org/wiki/E01_expressway_(Sri_Lanka) (last edited 24 Sep 2026)
> - https://en.wikipedia.org/wiki/E02_expressway_(Sri_Lanka) (last edited 18 Oct 2026)
> - https://en.wikipedia.org/wiki/E03_expressway_(Sri_Lanka) (last edited 2 Dec 2026)
> - https://en.wikipedia.org/wiki/Central_Expressway_(Sri_Lanka) (last edited 3 Dec 2026)
> - https://exway.rda.gov.lk/ (RDA EOM&M home page)
> - https://www.onlanka.com/news/sri-lanka-to-launch-three-expressway-projects-and-open-port-access-highway.html (dated 1 Dec 2026)
>
> Note: the Wikipedia and Onlanka pages are non-preapproved sources, so the wording above is paraphrased except for names and figures.
>
> OVERVIEW (Expressways_of_Sri_Lanka): the table lists E01, E02, E03, E04 (Central, Section II), Central Expressway (Sections I, III, IV), E06 Magampura, E09 Port Access Elevated Highway, Ruwanpura Expressway (no number), and NKB-Athurugiriya Elevated Highway (no number). It gives no interchange lists.
>
> 1. E01 Southern Expressway (Kottawa to Mattala, 200.45 km, completed 2020)
> Source: E01 article.
> Junction table (mileage given), in order:
> 1 Kottawa (0.0), start of E02
> 2 Kahathuduwa (5.9), start of E06 Ruwanpura
> 3 Gelanigama (13.7)
> 4 Dodangoda (34.8)
> 5 Welipanna (46.0)
> 6 Kurundugahahetekma (67.6)
> 7 Baddegama (79.8)
> 8 Pinnaduwa (95.3)
> The table stops at 8. The infobox "Major intersections" continues, with no mileage:
> 9 Imaduwa (A17); 10 Kokmaduwa (B465); 11 Kapuduwa (B275); 12 Aparekka (B284); 13 Beliatta (B54); 14 Bedigama (B410); 15 Kasagala (B387); 16 Agunukolapelessa (B465); 17 Barawakumbuka (A18); 18 Sooriyawewa (B562); 19 Andarawewa (E06); 20 Mattala (B631). South end: Mattala.
> Status: Kottawa-Galle opened 27 Nov 2011; Galle-Matara 15 Mar 2014; Matara-Hambantota (final stage) 23 Feb 2020. No per-interchange status given.
> Conflict: the Central and E01 pages put E06 as Ruwanpura, but the overview gives E06 as Magampura.
>
> 2. E02 Colombo Outer Circular Expressway (Arthur C. Clarke Expressway, 28.8 km overview, completed 2019)
> Source: E02 article, Connectivity table and infobox.
> North end: Kerawalapitiya (connects E03)
> 2 Kadawatha (connections: Colombo-Kandy Road; proposed Colombo-Kandy/Northern Expressway)
> 3 Kaduwela (Low Level Road; Peliyagoda-Mudungoda Road)
> 4 Kothalawala (Kaduwela-Malabe Road)
> 5 Athurugiriya (Malabe-Athurugiriya Road; proposed elevated way Orugodawatta-Athurugiriya)
> South end: Kottawa (High Level road; start of E01)
> Status conflicts: Phase 1 Kottawa-Kaduwela (11 km) "vested with the public" on 8 March 2014 (cited to 2014 news). Phase 2 Kaduwela-Kadawatha was "scheduled to be opened on 20 June 2015", with no confirmation of opening. Phase 3 Kadawatha-Kerawalapitiya has no opening date in the article. The overview says completed 2019, and the article's categories include "Proposed roads". The RDA exway page confirms Kerawalapitiya interchange is in operation (see below).
>
> 3. E03 Colombo-Katunayake Expressway (25.8 km, opened 27 Oct 2013)
> Source: E03 article, Interchanges section (numbered 1 to 5).
> 1 New Kelani Bridge Interchange
> 2 Peliyagoda Interchange
> 3 Kerawalapitiya Interchange (connects E02)
> 4 Ja-Ela Interchange
> 5 Katunayake Interchange
> The page says the highway opened 27 Oct 2013 and lists no closures. No per-interchange status. Speed limit 80 km/h for the first 8 km, 100 km/h after.
> The exway page also names Seeduwa and Peliyagoda as entry/exit points. Seeduwa is not on the Wikipedia list.
>
> 4. Central Expressway (E04 Sections I, III, IV, Kadawatha to Dambulla, 137 km)
> Source: Central Expressway article, Interchanges table (no numbers; distance from Kadawatha).
> Kadawatha (0.000), System IC, E02
> Gampaha (11.3), Service IC
> Veyangoda (22.0), Service IC
> Mirigama South (33.37), Service IC
> Mirigama North (37.8), Service/System IC
> Ambepussa (47.1), Junction with A6
> Nakalagamuwa (55.5), Service IC
> Pothuhara (62.8), Service IC (the text spells it Pothuhera)
> Dambokka (70.4), Service IC, A6
> Kurunegala (75.8), Service IC, A10
> Rideegama (92.6), Service IC
> Melsiripura (101.9), Service IC, A6
> Galewela (115.4), Service IC, A6
> Dambulla (129.5), Service IC, A9
> Dambulla (136.9), Service IC, A6
> Status: Stage 2 (Mirigama-Kurunegala) opened 15 Jan 2022, which is the only open section the page identifies. Stage 1 (Kadawatha-Mirigama) is under construction and over 53% complete, with the Kadawatha System Interchange targeted for early 2027 and the full section for mid-2028. Stage 3 Pothuhera-Rambukkana is over 90% civil work, scheduled for early 2027. Rambukkana-Galagedara is scheduled for 2028. Stage 4 (Kurunegala-Dambulla) has no status in the article. The article's lead also calls it a "Proposed road", which conflicts with its "2022-present" infobox. The Stage 2 text lists a Yaggapitiya interchange that is not in the table.
> Overview row for E04 Section II (Kurunegala-Mirigama, 40.9 km): completed 2022.
>
> 5. E06 Magampura Expressway (overview: 16.5 km, Andarawewa to Hambantota Port, completed 2019)
> No interchange list on any page. The E06 Wikipedia article is a redlink. Conflicts with E01 and the Central article, which call E06 Ruwanpura.
>
> 6. Ruwanpura Expressway (overview: 73.9 km, Kahathuduwa to Pelmadulla, no number)
> No interchange list. The overview's "expected 2023" is stale. Onlanka (1 Dec 2026) says construction of phase 1, Kahathuduwa-Ingiriya (25.82 km, four lanes, Rs 251.36 bn), starts that day, with completion by mid-2030.
>
> 7. E09 Port Access Elevated Highway (5.3 km, New Kelani Bridge to Colombo Port)
> Source: overview row, and Onlanka.
> The overview's E09 row says the end is "Port City" and the completion note is "New Kelani Bridge-Colombo Port in 2026". Its lead says "May 2025", which is stale and conflicts with the 2026 date.
> Onlanka (1 Dec 2026): the completed 5.3 km section from New Kelani Bridge to Colombo Port "will be opened today for port operations and the movement of freight vehicles", at a cost of Rs 68,337.22 million. This means open for port and freight traffic. The article does not say it is open to general traffic.
> No interchange list on any fetched page.
>
> 8. NKB-Athurugiriya Elevated Highway (overview: 17.3 km, no number)
> No interchange list. Under construction per overview, expected 2025 (stale). Not mentioned by Onlanka.
>
> Other items:
> - E07 appears only as a redlink in the navigation template. No page, no data.
> - Onlanka: Entrance No. 04, Colombo Port City to Lotus Roundabout (2.5 km, Rs 3 bn, ADB funded, completion end-2027), construction starts 1 Dec 2026. It is an access road, not a numbered expressway.
> - Onlanka: Central Expressway Kurunegala-Galewela (38.5 km, Rs 243.44 bn) starts construction 1 Dec 2026, as part of the 58.6 km Section 4, with completion by mid-2030.
>
> RDA EXWAY (https://exway.rda.gov.lk/, home page only):
> - No interchange list. The "Total Expressways", "Total Interchanges" and length counters appear with no values in the fetched text.
> - ETC is said to be available only on E03 and the Kerawalapitiya interchange of the Outer Circular Highway. The Wikipedia E01 article says ETC is "being installed" on the Southern Expressway, so these conflict.
> - Kerawalapitiya changes effective 22 Dec 2025, 12:00: Kerawalapitiya I (KIC1) is a transit terminal, Kerawalapitiya II (KIC2) is the entry/exit toll terminal; maximum speed 40 km/h at KIC1. Entry tickets for vehicles from Seeduwa and Peliyagoda are issued at those interchanges.
> - Emergency hotline 1969. No Port Access information.
>
> Gaps: no page gives coordinates, per-interchange open/closed status, or interchange lists for E06, E09, Ruwanpura or NKB-Athurugiriya. The E04 article (overview link) and the E09 article were not fetched.
>
> *(agent ID: a3a6172b00cc70730)*

**Outcome:** Used for interchange names and open/closed sections. Coordinates came from OpenStreetMap. The list is in `lib/services/expressways.dart`.

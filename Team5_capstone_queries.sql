-- =====================================================================
-- DAP Capstone - Team 5 (Learning Team 5)
-- Airline delays, Sep-Dec 2025 (BTS On-Time Performance, 2,321,137 flights)
-- SQL script with output summaries (SQLite)
--
-- Database: flights_capstone.db  (created by the Python notebook, Stage 5 Step 1)
-- Tables:
--   flights  : one row per scheduled flight (fact table, 2,321,137 rows)
--   carriers : CARRIER, CARRIER_NAME, CARRIER_TYPE   (14 rows)
--   airports : AIRPORT_ID, AIRPORT_CODE, CITY        (35 busiest airports)
-- Join keys:
--   flights.OP_UNIQUE_CARRIER = carriers.CARRIER
--   flights.ORIGIN_AIRPORT_ID / DEST_AIRPORT_ID = airports.AIRPORT_ID
-- OPERATED = 1 means the flight was not cancelled or diverted (used for delay analysis)
-- =====================================================================


-- ---------------------------------------------------------------------
-- Q0. Verification: row count must match pandas (2,321,137)
-- ---------------------------------------------------------------------
SELECT COUNT(*) AS flights_in_sql FROM flights;
-- Output: 2321137  -> matches pandas


-- ---------------------------------------------------------------------
-- Q1. OTP and cancellation rate by airline  (JOIN + GROUP BY)
-- Objective O1. OTP = % of operated flights arriving < 15 min late.
-- ---------------------------------------------------------------------
SELECT c.CARRIER_NAME, c.CARRIER_TYPE,
       COUNT(*)                                                         AS flights,
       ROUND(100.0 * AVG(f.CANCELLED), 2)                               AS cancel_pct,
       ROUND(100.0 * (1 - AVG(CASE WHEN f.OPERATED = 1 THEN f.ARR_DEL15 END)), 1) AS otp_pct
FROM flights f
JOIN carriers c ON f.OP_UNIQUE_CARRIER = c.CARRIER
GROUP BY c.CARRIER_NAME, c.CARRIER_TYPE
ORDER BY otp_pct DESC;
-- Output summary:
--   Best:  Delta Air Lines (Mainline) 82.2% OTP, 1.22% cancelled
--          Envoy Air 81.1%, Hawaiian 80.8%, SkyWest 80.7%, United 80.0%
--   Worst: JetBlue Airways (Low-cost) 72.8%, Frontier 75.4%, Allegiant 75.9%
--   Highest cancellations: Republic Airways 2.92%
--   Verified: identical to the pandas group-wise table (max difference 0.0 points)


-- ---------------------------------------------------------------------
-- Q2. Total delay minutes by cause  (aggregation)
-- Objective O2.
-- ---------------------------------------------------------------------
SELECT ROUND(SUM(CARRIER_DELAY)/1e6, 2)       AS carrier_m_min,
       ROUND(SUM(WEATHER_DELAY)/1e6, 2)       AS weather_m_min,
       ROUND(SUM(NAS_DELAY)/1e6, 2)           AS nas_m_min,
       ROUND(SUM(SECURITY_DELAY)/1e6, 2)      AS security_m_min,
       ROUND(SUM(LATE_AIRCRAFT_DELAY)/1e6, 2) AS late_aircraft_m_min
FROM flights
WHERE OPERATED = 1;
-- Output: carrier 11.15 M | weather 1.72 M | NAS 7.64 M | security 0.05 M | late aircraft 13.37 M
--   Shares: late aircraft 39.4%, carrier 32.9%, NAS 22.5%, weather 5.1%, security 0.1%
--   -> 72% of delay minutes come from carrier + late-aircraft causes


-- ---------------------------------------------------------------------
-- Q3. Busiest airports with the worst OTP  (JOIN + WHERE + HAVING)
-- Objectives O1 / O5.
-- ---------------------------------------------------------------------
SELECT a.AIRPORT_CODE, a.CITY,
       COUNT(*)                              AS departures,
       ROUND(100.0 * AVG(f.ARR_DEL15), 1)    AS late_pct,
       ROUND(AVG(f.TAXI_OUT), 1)             AS avg_taxi_out,
       ROUND(AVG(f.LATE_AIRCRAFT_DELAY), 1)  AS avg_late_aircraft_min
FROM flights f
JOIN airports a ON f.ORIGIN_AIRPORT_ID = a.AIRPORT_ID
WHERE f.OPERATED = 1
GROUP BY a.AIRPORT_CODE, a.CITY
HAVING COUNT(*) >= 20000
ORDER BY late_pct DESC
LIMIT 10;
-- Output summary (late % | avg taxi-out min):
--   LGA 30.1 | 27.5    ORD 27.8 | 27.7    DCA 26.3 | 22.2    BOS 25.9 | 21.2
--   JFK 25.7 | 28.4    EWR 25.6 | 26.6    DFW 25.4 | 19.3    FLL 24.6 | 16.8
--   PHL 24.1 | 21.7    MIA 22.9 | 20.3
--   (network median taxi-out = 16 min)


-- ---------------------------------------------------------------------
-- Q4. Late % by time-of-day band  (CASE WHEN)
-- Objective O4 - the "snowball" through the day.
-- ---------------------------------------------------------------------
SELECT CASE WHEN DEP_HOUR BETWEEN 5 AND 9   THEN '1 Morning (05-09)'
            WHEN DEP_HOUR BETWEEN 10 AND 13 THEN '2 Midday (10-13)'
            WHEN DEP_HOUR BETWEEN 14 AND 17 THEN '3 Afternoon (14-17)'
            WHEN DEP_HOUR BETWEEN 18 AND 21 THEN '4 Evening (18-21)'
            ELSE '5 Night (22-04)' END          AS time_band,
       COUNT(*)                                AS flights,
       ROUND(100.0 * AVG(ARR_DEL15), 1)        AS late_pct,
       ROUND(AVG(LATE_AIRCRAFT_DELAY), 1)      AS avg_late_aircraft_min
FROM flights
WHERE OPERATED = 1
GROUP BY time_band
ORDER BY time_band;
-- Output:
--   Morning   681,099 flights  12.6% late  1.9 min knock-on
--   Midday    566,982          19.5%       5.5
--   Afternoon 542,215          26.8%       8.0
--   Evening   426,830          29.2%       9.8
--   Night      69,980          22.9%       6.8


-- ---------------------------------------------------------------------
-- Q5. Routes with the highest late %  (two JOINs to the same lookup table)
-- ---------------------------------------------------------------------
SELECT o.AIRPORT_CODE || '-' || d.AIRPORT_CODE  AS route,
       COUNT(*)                                 AS flights,
       SUM(f.ARR_DEL15)                         AS late_flights,
       ROUND(100.0 * AVG(f.ARR_DEL15), 1)       AS late_pct
FROM flights f
JOIN airports o ON f.ORIGIN_AIRPORT_ID = o.AIRPORT_ID
JOIN airports d ON f.DEST_AIRPORT_ID   = d.AIRPORT_ID
WHERE f.OPERATED = 1
GROUP BY route
HAVING COUNT(*) >= 2000
ORDER BY late_pct DESC
LIMIT 10;
-- Output (late %): LAS-SFO 37.3, ORD-BOS 37.1, LGA-ORD 37.1, ORD-LGA 35.6, LAS-SAN 34.2,
--                  LAX-SFO 34.0, SFO-SAN 33.9, LGA-DFW 33.6, DFW-LGA 33.6, DCA-BOS 33.2


-- ---------------------------------------------------------------------
-- Q6. Airport delay-profile table that feeds the Python PCA  (SQL -> Python)
-- Objective O5. 122 = number of days from 1 Sep to 31 Dec 2025.
-- ---------------------------------------------------------------------
SELECT f.ORIGIN_AIRPORT_ID                                          AS airport_id,
       a.AIRPORT_CODE                                               AS airport,
       COUNT(*) / 122.0                                             AS flights_per_day,
       100.0 * AVG(f.CANCELLED)                                      AS cancel_pct,
       100.0 * AVG(CASE WHEN f.OPERATED = 1 THEN f.ARR_DEL15 END)    AS late_pct,
       AVG(CASE WHEN f.OPERATED = 1 THEN f.DEP_DELAY END)            AS avg_dep_delay,
       AVG(CASE WHEN f.OPERATED = 1 THEN f.TAXI_OUT END)             AS avg_taxi_out,
       AVG(CASE WHEN f.OPERATED = 1 THEN f.WEATHER_DELAY END)        AS weather_min,
       AVG(CASE WHEN f.OPERATED = 1 THEN f.NAS_DELAY END)            AS nas_min,
       AVG(CASE WHEN f.OPERATED = 1 THEN f.CARRIER_DELAY END)        AS carrier_min,
       AVG(CASE WHEN f.OPERATED = 1 THEN f.LATE_AIRCRAFT_DELAY END)  AS late_aircraft_min
FROM flights f
JOIN airports a ON f.ORIGIN_AIRPORT_ID = a.AIRPORT_ID
GROUP BY f.ORIGIN_AIRPORT_ID;
-- Output: 35 rows x 11 columns, e.g.
--   ATL 861 flights/day, 1.26% cancelled, 19.5% late, 16.3 min taxi-out
--   ORD 955 flights/day, 27.8% late, 27.7 min taxi-out, 2.04 weather min/flight
-- Used in Python: StandardScaler -> PCA. PC1 = 55.5%, PC2 = 18.0% of variance.


-- ---------------------------------------------------------------------
-- Q7 (extra). Cancellations by month and reason
-- Context check for the November spike.
-- ---------------------------------------------------------------------
SELECT MONTH,
       SUM(CASE WHEN CANCELLATION_CODE = 'A' THEN 1 ELSE 0 END) AS carrier,
       SUM(CASE WHEN CANCELLATION_CODE = 'B' THEN 1 ELSE 0 END) AS weather,
       SUM(CASE WHEN CANCELLATION_CODE = 'C' THEN 1 ELSE 0 END) AS nas,
       SUM(CASE WHEN CANCELLATION_CODE = 'D' THEN 1 ELSE 0 END) AS security
FROM flights
WHERE CANCELLED = 1
GROUP BY MONTH;
-- Output: Sep 1,062 / 1,114 / 710 / 0     Oct 1,167 / 1,120 / 916 / 1
--         Nov 2,045 / 4,320 / 7,793 / 37  Dec 3,124 / 5,021 / 854 / 2
-- November NAS cancellations peak on 7-15 Nov, matching the FAA emergency order that cut
-- flights at 40 high-traffic airports from 7 Nov 2025 during the US government shutdown.

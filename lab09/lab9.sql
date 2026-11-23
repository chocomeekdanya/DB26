CREATE OR REPLACE PROCEDURE sp_insert_flight(
    p_flight_id INT,
    p_flight_no VARCHAR,
    p_sch_dep TIMESTAMP,
    p_sch_arr TIMESTAMP,
    p_dep_airport_id INT,
    p_arr_airport_id INT,
    p_dep_gate TEXT,
    p_arr_gate VARCHAR,
    p_airline_id INT,
    p_status VARCHAR
)
LANGUAGE plpgsql AS $$
BEGIN
    INSERT INTO flights (
        flight_id, flight_no, sch_departure_time, sch_arrival_time,
        departing_airport_id, arriving_airport_id, departing_gate, arriving_gate,
        airline_id, status, act_departure_time, act_arrival_time, created_at, updated_at
    ) VALUES (
        p_flight_id, p_flight_no, p_sch_dep, p_sch_arr,
        p_dep_airport_id, p_arr_airport_id, p_dep_gate, p_arr_gate,
        p_airline_id, p_status, p_sch_dep, p_sch_arr, CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
    );
END;
$$;

CALL sp_insert_flight(1001, 'KZ-101', '2026-11-25 08:30:00', '2026-11-25 12:15:00', 1, 2, 'A1', 'B4', 5, 'Scheduled');
SELECT flight_id, flight_no, departing_airport_id, arriving_airport_id, airline_id, status
FROM flights WHERE flight_id = 1001;


-- Task 2: Stored procedure to update the status of a flight
CREATE OR REPLACE PROCEDURE sp_update_flight_status(
    p_flight_id INT,
    p_new_status VARCHAR
)
LANGUAGE plpgsql AS $$
BEGIN
    UPDATE flights
    SET status = p_new_status,
        updated_at = CURRENT_TIMESTAMP
    WHERE flight_id = p_flight_id;
END;
$$;

CALL sp_update_flight_status(1001, 'Boarding');
SELECT flight_id, flight_no, status, DATE(updated_at) AS updated_date
FROM flights WHERE flight_id = 1001;


-- Task 3: Stored procedure returning a list of flights departing from a specific airport
CREATE OR REPLACE PROCEDURE sp_flights_from_airport(
    IN p_airport_id INT,
    INOUT ref REFCURSOR
)
LANGUAGE plpgsql AS $$
BEGIN
    OPEN ref FOR
    SELECT f.flight_id, f.flight_no, a.airline_name,
           dep.airport_name AS departure_airport,
           arr.airport_name AS arrival_airport,
           f.sch_departure_time, f.status
    FROM flights f
    JOIN airline a ON f.airline_id = a.airline_id
    JOIN airport dep ON f.departing_airport_id = dep.airport_id
    JOIN airport arr ON f.arriving_airport_id = arr.airport_id
    WHERE f.departing_airport_id = p_airport_id
    ORDER BY f.flight_id
    LIMIT 5;
END;
$$;

BEGIN;
CALL sp_flights_from_airport(1, 'cur_dep');
FETCH ALL FROM cur_dep;
COMMIT;


-- Task 4: Function to calculate the average delay time of flights arriving at a specific airport
CREATE OR REPLACE FUNCTION fn_avg_arrival_delay(p_airport_id INT)
RETURNS INTERVAL
LANGUAGE plpgsql AS $$
DECLARE
    v_avg_delay INTERVAL;
BEGIN
    SELECT AVG(act_arrival_time - sch_arrival_time)
    INTO v_avg_delay
    FROM flights
    WHERE arriving_airport_id = p_airport_id;

    RETURN COALESCE(v_avg_delay, INTERVAL '0 seconds');
END;
$$;

SELECT airport_id, airport_name, fn_avg_arrival_delay(airport_id) AS avg_arrival_delay
FROM airport
WHERE airport_id IN (1, 2, 5, 7, 8);


-- Task 5: Stored procedure listing all passengers for a given flight number
CREATE OR REPLACE PROCEDURE sp_passengers_by_flight_no(
    IN p_flight_no VARCHAR,
    INOUT ref REFCURSOR
)
LANGUAGE plpgsql AS $$
BEGIN
    OPEN ref FOR
    SELECT DISTINCT p.passenger_id,
           p.first_name || ' ' || p.last_name AS full_name,
           p.passport_number,
           p.country_of_citizenship
    FROM flights f
    JOIN booking_flight bf ON f.flight_id = bf.flight_id
    JOIN booking b ON bf.booking_id = b.booking_id
    JOIN passengers p ON b.passenger_id = p.passenger_id
    WHERE f.flight_no = p_flight_no
    ORDER BY p.passenger_id
    LIMIT 6;
END;
$$;

BEGIN;
CALL sp_passengers_by_flight_no('US-AK', 'cur_pax');
FETCH ALL FROM cur_pax;
COMMIT;


-- Task 6: Stored procedure to find the passenger who has taken the greatest number of flights
CREATE OR REPLACE PROCEDURE sp_top_frequent_passenger(
    INOUT p_passenger_id INT DEFAULT NULL,
    INOUT p_full_name TEXT DEFAULT NULL,
    INOUT p_total_flights BIGINT DEFAULT NULL
)
LANGUAGE plpgsql AS $$
BEGIN
    SELECT p.passenger_id,
           p.first_name || ' ' || p.last_name,
           COUNT(bf.flight_id)
    INTO p_passenger_id, p_full_name, p_total_flights
    FROM passengers p
    JOIN booking b ON p.passenger_id = b.passenger_id
    JOIN booking_flight bf ON b.booking_id = bf.booking_id
    GROUP BY p.passenger_id, p.first_name, p.last_name
    ORDER BY COUNT(bf.flight_id) DESC, p.passenger_id ASC
    LIMIT 1;
END;
$$;

CALL sp_top_frequent_passenger();


-- Task 7: Stored procedure to find all flights delayed by more than 24 hours
CREATE OR REPLACE PROCEDURE sp_delayed_flights_24h(INOUT ref REFCURSOR)
LANGUAGE plpgsql AS $$
BEGIN
    OPEN ref FOR
    SELECT flight_id, flight_no, airline_id,
           sch_departure_time, act_departure_time,
           (act_departure_time - sch_departure_time) AS delay_duration,
           status
    FROM flights
    WHERE (act_departure_time - sch_departure_time) > INTERVAL '24 hours'
    ORDER BY flight_id
    LIMIT 5;
END;
$$;

BEGIN;
CALL sp_delayed_flights_24h('cur_delayed');
FETCH ALL FROM cur_delayed;
COMMIT;


-- Task 8: Function that counts the number of flights for each airline
CREATE OR REPLACE FUNCTION fn_flights_per_airline()
RETURNS TABLE (
    airline_id INT,
    airline_code VARCHAR,
    airline_name VARCHAR,
    flight_count BIGINT
)
LANGUAGE plpgsql AS $$
BEGIN
    RETURN QUERY
    SELECT a.airline_id, a.airline_code, a.airline_name, COUNT(f.flight_id) AS flight_count
    FROM airline a
    LEFT JOIN flights f ON a.airline_id = f.airline_id
    GROUP BY a.airline_id, a.airline_code, a.airline_name
    ORDER BY flight_count DESC, a.airline_id ASC;
END;
$$;

SELECT * FROM fn_flights_per_airline() LIMIT 5;


-- Task 9: Stored procedure to calculate the average ticket price for a specific flight
CREATE OR REPLACE PROCEDURE sp_avg_ticket_price_flight(
    IN p_flight_id INT,
    INOUT p_flight_no VARCHAR DEFAULT NULL,
    INOUT p_avg_ticket_price NUMERIC(10,2) DEFAULT NULL
)
LANGUAGE plpgsql AS $$
BEGIN
    SELECT f.flight_no, ROUND(AVG(b.ticket_price), 2)
    INTO p_flight_no, p_avg_ticket_price
    FROM flights f
    JOIN booking_flight bf ON f.flight_id = bf.flight_id
    JOIN booking b ON bf.booking_id = b.booking_id
    WHERE f.flight_id = p_flight_id
    GROUP BY f.flight_no;
END;
$$;

CALL sp_avg_ticket_price_flight(108);


-- Task 10: Stored procedure to find the flight with the highest ticket price
CREATE OR REPLACE PROCEDURE sp_highest_ticket_price_flight(
    INOUT p_flight_no VARCHAR DEFAULT NULL,
    INOUT p_departure_airport VARCHAR DEFAULT NULL,
    INOUT p_arrival_airport VARCHAR DEFAULT NULL,
    INOUT p_ticket_price NUMERIC(7,2) DEFAULT NULL
)
LANGUAGE plpgsql AS $$
BEGIN
    SELECT f.flight_no, dep.airport_name, arr.airport_name, b.ticket_price
    INTO p_flight_no, p_departure_airport, p_arrival_airport, p_ticket_price
    FROM booking b
    JOIN booking_flight bf ON b.booking_id = bf.booking_id
    JOIN flights f ON bf.flight_id = f.flight_id
    JOIN airport dep ON f.departing_airport_id = dep.airport_id
    JOIN airport arr ON f.arriving_airport_id = arr.airport_id
    ORDER BY b.ticket_price DESC, f.flight_id ASC
    LIMIT 1;
END;
$$;

CALL sp_highest_ticket_price_flight();


-- Task 11: Stored procedure to insert a new passenger into the passengers table
CREATE OR REPLACE PROCEDURE sp_insert_passenger(
    p_first_name VARCHAR,
    p_last_name VARCHAR,
    p_dob DATE,
    p_gender VARCHAR,
    p_citizenship VARCHAR,
    p_residence VARCHAR,
    p_passport VARCHAR
)
LANGUAGE plpgsql AS $$
DECLARE
    v_next_id INT;
BEGIN
    SELECT COALESCE(MAX(passenger_id), 0) + 1 INTO v_next_id FROM passengers;

    INSERT INTO passengers (
        passenger_id, first_name, last_name, date_of_birth, gender,
        country_of_citizenship, country_of_residence, passport_number,
        created_at, updated_at
    ) VALUES (
        v_next_id, p_first_name, p_last_name, p_dob, p_gender,
        p_citizenship, p_residence, p_passport,
        CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
    );
END;
$$;

CALL sp_insert_passenger('Daniil', 'Pushkin', '2005-04-12', 'Male', 'Kazakhstan', 'Kazakhstan', 'N20269991');
SELECT passenger_id, first_name, last_name, country_of_citizenship, country_of_residence, passport_number
FROM passengers WHERE passenger_id = 201;


-- Task 12: Stored procedure to update a passenger's country of residence using passenger_id
CREATE OR REPLACE PROCEDURE sp_update_passenger_residence(
    p_passenger_id INT,
    p_new_residence VARCHAR
)
LANGUAGE plpgsql AS $$
BEGIN
    UPDATE passengers
    SET country_of_residence = p_new_residence,
        updated_at = CURRENT_TIMESTAMP
    WHERE passenger_id = p_passenger_id;
END;
$$;

CALL sp_update_passenger_residence(201, 'Germany');
SELECT passenger_id, first_name, last_name, country_of_citizenship, country_of_residence
FROM passengers WHERE passenger_id = 201;


-- Task 13: Stored procedure to delete a booking using booking_id after checking dependent tables
CREATE OR REPLACE PROCEDURE sp_delete_booking_safe(
    IN p_booking_id INT,
    INOUT p_result TEXT DEFAULT NULL
)
LANGUAGE plpgsql AS $$
DECLARE
    v_has_deps BOOLEAN;
BEGIN
    SELECT (
        EXISTS (SELECT 1 FROM booking_flight WHERE booking_id = p_booking_id) OR
        EXISTS (SELECT 1 FROM baggage WHERE booking_id = p_booking_id) OR
        EXISTS (SELECT 1 FROM baggage_check WHERE booking_id = p_booking_id) OR
        EXISTS (SELECT 1 FROM boarding_pass WHERE booking_id = p_booking_id)
    ) INTO v_has_deps;

    IF v_has_deps THEN
        p_result := 'BLOCKED: Related records exist in dependent tables for booking_id = ' || p_booking_id;
    ELSE
        DELETE FROM booking WHERE booking_id = p_booking_id;
        p_result := 'DELETED: Booking ' || p_booking_id || ' removed cleanly (no dependent records)';
    END IF;
END;
$$;

CALL sp_delete_booking_safe(1);
CALL sp_delete_booking_safe(502);


-- Task 14: Function returning total number of passengers from a given country of citizenship
CREATE OR REPLACE FUNCTION fn_count_passengers_by_country(p_country VARCHAR)
RETURNS BIGINT
LANGUAGE plpgsql AS $$
DECLARE
    v_total BIGINT;
BEGIN
    SELECT COUNT(*) INTO v_total
    FROM passengers
    WHERE country_of_citizenship = p_country;

    RETURN v_total;
END;
$$;

SELECT 'China' AS country, fn_count_passengers_by_country('China') AS total_passengers
UNION ALL
SELECT 'France', fn_count_passengers_by_country('France')
UNION ALL
SELECT 'Kazakhstan', fn_count_passengers_by_country('Kazakhstan');


-- Task 15: Function calculating total revenue generated by bookings for a given airline
CREATE OR REPLACE FUNCTION fn_airline_total_revenue(p_airline_id INT)
RETURNS NUMERIC(12,2)
LANGUAGE plpgsql AS $$
DECLARE
    v_revenue NUMERIC(12,2);
BEGIN
    SELECT COALESCE(SUM(b.ticket_price), 0.00)
    INTO v_revenue
    FROM booking b
    JOIN booking_flight bf ON b.booking_id = bf.booking_id
    JOIN flights f ON bf.flight_id = f.flight_id
    WHERE f.airline_id = p_airline_id;

    RETURN v_revenue;
END;
$$;

SELECT airline_id, airline_name, fn_airline_total_revenue(airline_id) AS total_revenue
FROM airline
WHERE airline_id IN (1, 40, 29, 8, 35)
ORDER BY total_revenue DESC;


-- Task 16: Stored procedure displaying all bookings made by a specific passenger
CREATE OR REPLACE PROCEDURE sp_passenger_bookings(
    IN p_passenger_id INT,
    INOUT ref REFCURSOR
)
LANGUAGE plpgsql AS $$
BEGIN
    OPEN ref FOR
    SELECT booking_id, created_at AS booking_date, status, booking_platform, ticket_price
    FROM booking
    WHERE passenger_id = p_passenger_id
    ORDER BY booking_id;
END;
$$;

BEGIN;
CALL sp_passenger_bookings(1, 'cur_pax_bookings');
FETCH ALL FROM cur_pax_bookings;
COMMIT;


-- Task 17: Stored procedure finding passengers who booked more than a specified number of flights
CREATE OR REPLACE PROCEDURE sp_passengers_more_than_n_flights(
    IN p_min_flights INT,
    INOUT ref REFCURSOR
)
LANGUAGE plpgsql AS $$
BEGIN
    OPEN ref FOR
    SELECT p.passenger_id,
           p.first_name || ' ' || p.last_name AS full_name,
           COUNT(bf.flight_id) AS booked_flights
    FROM passengers p
    JOIN booking b ON p.passenger_id = b.passenger_id
    JOIN booking_flight bf ON b.booking_id = bf.booking_id
    GROUP BY p.passenger_id, p.first_name, p.last_name
    HAVING COUNT(bf.flight_id) > p_min_flights
    ORDER BY booked_flights DESC, p.passenger_id ASC;
END;
$$;

BEGIN;
CALL sp_passengers_more_than_n_flights(10, 'cur_freq');
FETCH ALL FROM cur_freq;
COMMIT;


-- Task 18: Function returning number of flights arriving at a given airport within a date range
CREATE OR REPLACE FUNCTION fn_arrivals_in_date_range(
    p_airport_id INT,
    p_start_date TIMESTAMP,
    p_end_date TIMESTAMP
)
RETURNS BIGINT
LANGUAGE plpgsql AS $$
DECLARE
    v_count BIGINT;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM flights
    WHERE arriving_airport_id = p_airport_id
      AND sch_arrival_time BETWEEN p_start_date AND p_end_date;

    RETURN v_count;
END;
$$;

SELECT fn_arrivals_in_date_range(10, '2023-01-01 00:00:00', '2023-12-31 23:59:59') AS arrivals_count_2023;


-- Task 19: Stored procedure updating status of all bookings older than a specified date
CREATE OR REPLACE PROCEDURE sp_update_old_bookings_status(
    p_cutoff_date TIMESTAMP,
    p_new_status VARCHAR
)
LANGUAGE plpgsql AS $$
BEGIN
    UPDATE booking
    SET status = p_new_status,
        updated_at = CURRENT_TIMESTAMP
    WHERE created_at < p_cutoff_date;
END;
$$;

CALL sp_update_old_bookings_status('2023-05-01 00:00:00', 'Archived');
SELECT status, COUNT(*) AS bookings_count
FROM booking
WHERE created_at < '2023-05-01 00:00:00'
GROUP BY status;


-- Task 20: Function returning a passenger's full name and total bookings (with missing-passenger handling)
CREATE OR REPLACE FUNCTION fn_passenger_booking_summary(p_passenger_id INT)
RETURNS TABLE (
    passenger_id INT,
    full_name TEXT,
    total_bookings BIGINT
)
LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM passengers p WHERE p.passenger_id = p_passenger_id) THEN
        RAISE NOTICE 'Passenger with ID % does not exist.', p_passenger_id;
        RETURN QUERY SELECT p_passenger_id, 'Passenger Not Found'::TEXT, 0::BIGINT;
        RETURN;
    END IF;

    RETURN QUERY
    SELECT p.passenger_id,
           (p.first_name || ' ' || p.last_name)::TEXT AS full_name,
           COUNT(b.booking_id) AS total_bookings
    FROM passengers p
    LEFT JOIN booking b ON p.passenger_id = b.passenger_id
    WHERE p.passenger_id = p_passenger_id
    GROUP BY p.passenger_id, p.first_name, p.last_name;
END;
$$;

SELECT * FROM fn_passenger_booking_summary(1)
UNION ALL
SELECT * FROM fn_passenger_booking_summary(9999);

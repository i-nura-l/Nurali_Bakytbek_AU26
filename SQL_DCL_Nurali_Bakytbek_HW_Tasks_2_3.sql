-- TASK 2

-- 1. user rentaluser, can only connect
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rentaluser') THEN
        CREATE ROLE rentaluser LOGIN PASSWORD 'rentalpassword';
    END IF;
END $$;

GRANT CONNECT ON DATABASE dvdrental TO rentaluser;

-- check: user can connect but cannot read anything yet
SET ROLE rentaluser;
SELECT * FROM public.customer;
-- ERROR: permission denied for table customer
RESET ROLE;


-- 2. read access to customer
GRANT SELECT ON public.customer TO rentaluser;

SET ROLE rentaluser;
SELECT customer_id, first_name, last_name, email FROM public.customer;
-- 599 rows

SELECT * FROM public.payment;
-- ERROR: permission denied for table payment (only customer was granted)
RESET ROLE;


-- 3. group rental
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'rental') THEN
        CREATE ROLE rental NOLOGIN;
    END IF;
END $$;

GRANT rental TO rentaluser;

SELECT r.rolname AS group_name, m.rolname AS member
FROM pg_auth_members am
JOIN pg_roles r ON r.oid = am.roleid
JOIN pg_roles m ON m.oid = am.member
WHERE r.rolname = 'rental';


-- 4. INSERT and UPDATE on rental for the group
/* the sequence is needed for the new rental_id. SELECT only on rental_id column is
   needed because UPDATE ... WHERE rental_id = ... has to read this column,
   without it the update gives permission denied */
GRANT INSERT, UPDATE ON public.rental TO rental;
GRANT SELECT (rental_id) ON public.rental TO rental;
GRANT USAGE ON SEQUENCE public.rental_rental_id_seq TO rental;

SET ROLE rentaluser;

INSERT INTO public.rental (rental_date, inventory_id, customer_id, return_date, staff_id)
VALUES (now(), 1, 3, NULL, 1);
-- INSERT 0 1

UPDATE public.rental
SET return_date = now()
WHERE rental_id = 1;
-- UPDATE 1

DELETE FROM public.rental WHERE rental_id = 1;
-- ERROR: permission denied for table rental (no DELETE)
RESET ROLE;


-- 5. revoke INSERT
REVOKE INSERT ON public.rental FROM rental;

SET ROLE rentaluser;
INSERT INTO public.rental (rental_date, inventory_id, customer_id, return_date, staff_id)
VALUES (now(), 2, 3, NULL, 1);
-- ERROR: permission denied for table rental

UPDATE public.rental
SET return_date = now()
WHERE rental_id = 2;
-- UPDATE 1 (update still works)
RESET ROLE;


-- 6. personal role for customer MARY SMITH
-- check that she has rentals and payments (64 and 64)
SELECT c.customer_id, c.first_name, c.last_name,
       (SELECT COUNT(*) FROM public.rental r WHERE r.customer_id = c.customer_id) AS rentals,
       (SELECT COUNT(*) FROM public.payment p WHERE p.customer_id = c.customer_id) AS payments
FROM public.customer c
WHERE c.first_name = 'MARY' AND c.last_name = 'SMITH';

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'client_mary_smith') THEN
        CREATE ROLE client_mary_smith LOGIN PASSWORD 'marypassword';
    END IF;
END $$;

GRANT CONNECT ON DATABASE dvdrental TO client_mary_smith;
GRANT SELECT ON public.customer, public.rental, public.payment TO client_mary_smith;


-- TASK 3

/* RLS is turned on for rental, payment and customer. the client policies compare the
   role name with 'client_' || first_name || '_' || last_name, so the role sees only rows
   with her customer_id. customer also needs RLS, because the policy reads customer to
   find her id, and without RLS she could see all other customers there.
   after RLS is on, other non-owner roles see nothing, so rentaluser and the rental group
   also get policies, otherwise task 2 would stop working */

ALTER TABLE public.rental   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS client_own_customer ON public.customer;
CREATE POLICY client_own_customer ON public.customer
    FOR SELECT TO client_mary_smith
    USING ('client_' || LOWER(first_name) || '_' || LOWER(last_name) = current_user);

DROP POLICY IF EXISTS client_own_rental ON public.rental;
CREATE POLICY client_own_rental ON public.rental
    FOR SELECT TO client_mary_smith
    USING (customer_id = (SELECT c.customer_id FROM public.customer c
                          WHERE 'client_' || LOWER(c.first_name) || '_' || LOWER(c.last_name) = current_user));

DROP POLICY IF EXISTS client_own_payment ON public.payment;
CREATE POLICY client_own_payment ON public.payment
    FOR SELECT TO client_mary_smith
    USING (customer_id = (SELECT c.customer_id FROM public.customer c
                          WHERE 'client_' || LOWER(c.first_name) || '_' || LOWER(c.last_name) = current_user));

DROP POLICY IF EXISTS rentaluser_all_customers ON public.customer;
CREATE POLICY rentaluser_all_customers ON public.customer
    FOR SELECT TO rentaluser
    USING (true);

DROP POLICY IF EXISTS rental_group_all_rentals ON public.rental;
CREATE POLICY rental_group_all_rentals ON public.rental
    FOR ALL TO rental
    USING (true) WITH CHECK (true);

SELECT tablename, policyname, roles, cmd FROM pg_policies ORDER BY tablename;


-- checks
SET ROLE client_mary_smith;

-- 1) allowed: only her rows
SELECT customer_id, COUNT(*) FROM public.rental GROUP BY customer_id;
-- customer_id 1, count 64

SELECT customer_id, COUNT(*), SUM(amount) FROM public.payment GROUP BY customer_id;
-- customer_id 1, count 64, sum 439.37

SELECT customer_id, first_name, last_name FROM public.customer;
-- 1 row, MARY SMITH

-- 2) other customers: zero rows or error
SELECT * FROM public.rental WHERE customer_id = 2;
-- 0 rows

SELECT * FROM public.payment WHERE customer_id = 2;
-- 0 rows

SELECT * FROM public.payment_p2017_01;
-- ERROR: permission denied for table payment_p2017_01 (partitions are not granted)

UPDATE public.rental SET return_date = now() WHERE customer_id = 1;
-- ERROR: permission denied for table rental (she can only read)
RESET ROLE;

-- rentaluser still sees all customers after RLS
SET ROLE rentaluser;
SELECT COUNT(*) FROM public.customer;
-- 599
RESET ROLE;
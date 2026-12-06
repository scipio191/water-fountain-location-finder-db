CREATE OR REPLACE FUNCTION fountains.update_fountain_status(
    p_fountain_id int,
    p_status_id   int
)
RETURNS TABLE (
    id            int,
    name          varchar,
    opening_hours varchar,
    location      varchar,
    address       varchar,
    status_id     int,
    status        varchar
)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE fountains.details d
    SET status = p_status_id
    WHERE d.id = p_fountain_id;

    -- Returns the updated row (empty if the fountain id doesn't exist)
    RETURN QUERY
    SELECT fd.id, fd.name, fd.opening_hours, fd.location,
           fd.address, fd.status_id, fd.status
    FROM fountains.fountain_details fd
    WHERE fd.id = p_fountain_id;
END;
$$;
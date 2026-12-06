CREATE OR REPLACE VIEW fountains.fountain_details AS
SELECT
    fd.id,
    fd.name,
    fd.opening_hours,
    fd.location,
    fd.address,
    fd.status    AS status_id,
    fs.status    AS status
FROM fountains.details fd
INNER JOIN fountains.status fs ON fd.status = fs.id;
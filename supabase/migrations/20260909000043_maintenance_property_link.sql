-- Migration 043 (requested by owner 2026-11-26). Not yet applied to any live database.
-- Additive, backward compatible: maintenance_requests already has a nullable property_id column that is never
-- populated, so property scoping depends on the free-text property_name. This backfills property_id where the
-- name matches exactly one of the same manager's properties, and keeps it filled on insert/update.
-- Existing RLS policies are NOT changed.
CREATE OR REPLACE FUNCTION public.maintenance_fill_property_id() RETURNS trigger
LANGUAGE plpgsql SET search_path=public AS $$
DECLARE v_id uuid; v_n int;
BEGIN
  IF NEW.property_id IS NULL AND NULLIF(btrim(COALESCE(NEW.property_name,'')),'') IS NOT NULL THEN
    SELECT count(*), min(p.id::text)::uuid INTO v_n, v_id
    FROM public.properties p WHERE p.manager_id=NEW.manager_id AND p.name=NEW.property_name;
    IF v_n = 1 THEN NEW.property_id := v_id; END IF;
  END IF;
  RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_maintenance_fill_property_id ON public.maintenance_requests;
CREATE TRIGGER trg_maintenance_fill_property_id BEFORE INSERT OR UPDATE OF property_name, property_id, manager_id
ON public.maintenance_requests FOR EACH ROW EXECUTE FUNCTION public.maintenance_fill_property_id();

UPDATE public.maintenance_requests m SET property_id = x.id
FROM (SELECT m2.id AS mid, (array_agg(p.id))[1] AS id FROM public.maintenance_requests m2
      JOIN public.properties p ON p.manager_id=m2.manager_id AND p.name=m2.property_name
      WHERE m2.property_id IS NULL GROUP BY m2.id HAVING count(*)=1) x
WHERE m.id = x.mid;

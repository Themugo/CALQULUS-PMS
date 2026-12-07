-- Align the persisted portal identity defaults with the approved five-workspace design.
-- Portal identities remain editable through Platform Admin / Brand Studio after this migration.
UPDATE public.platform_portal_identities
SET primary_hex = CASE portal_id
  WHEN 'agency' THEN '#102D4D'       -- Deep Navy
  WHEN 'manager' THEN '#8B2342'      -- Garnet / Maroon
  WHEN 'landlord' THEN '#1769D2'     -- Premium Blue
  WHEN 'tenant' THEN '#0D9488'       -- Teal
  WHEN 'platform_admin' THEN '#7043B8' -- Premium Purple
  ELSE primary_hex
END,
updated_at = now()
WHERE portal_id IN ('agency', 'manager', 'landlord', 'tenant', 'platform_admin');

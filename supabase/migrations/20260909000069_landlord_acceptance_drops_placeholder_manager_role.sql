-- 069: a landlord who signs up through the manager form keeps a placeholder pending 'manager' role (and profile) next to
-- the landlord role, which resolves them as a pending manager and lets manager-only functions treat them as one.
-- Accepting an invitation now removes the placeholder (only when pending and the user manages no property).
CREATE OR REPLACE FUNCTION public.accept_landlord_invitation(p_token text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_inv   public.landlord_invitations%ROWTYPE;
  v_email text;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'must be signed in to accept an invitation';
  END IF;

  SELECT * INTO v_inv FROM public.landlord_invitations WHERE token = p_token FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'invitation not found'; END IF;

  IF v_inv.status = 'accepted' THEN
    IF EXISTS (SELECT 1 FROM public.property_landlords
               WHERE property_id = v_inv.property_id AND landlord_user_id = auth.uid()) THEN
      RETURN v_inv.id;
    END IF;
    RAISE EXCEPTION 'invitation has already been accepted';
  END IF;
  IF v_inv.status <> 'pending' THEN
    RAISE EXCEPTION 'invitation is not pending (status: %)', v_inv.status;
  END IF;
  IF v_inv.expires_at < now() THEN RAISE EXCEPTION 'invitation has expired'; END IF;

  v_email := COALESCE(auth.jwt() ->> 'email', (SELECT u.email FROM auth.users u WHERE u.id = auth.uid()));
  IF v_email IS NULL OR lower(v_email) <> lower(v_inv.email) THEN
    RAISE EXCEPTION 'invitation email does not match your account email';
  END IF;

  IF EXISTS (SELECT 1 FROM public.property_landlords
             WHERE property_id = v_inv.property_id AND landlord_user_id <> auth.uid()) THEN
    RAISE EXCEPTION 'this property already has an owner; ask the manager to add you as a co-owner';
  END IF;

  INSERT INTO public.property_landlords (property_id, landlord_user_id, manager_id, revenue_share_pct)
  VALUES (v_inv.property_id, auth.uid(), v_inv.manager_id, 100)
  ON CONFLICT (property_id, landlord_user_id) DO UPDATE SET manager_id = EXCLUDED.manager_id;

  INSERT INTO public.user_roles (user_id, role, approval_status)
  VALUES (auth.uid(), 'landlord', 'approved')
  ON CONFLICT (user_id, role) DO NOTHING;
  -- drop the placeholder pending manager role/profile the manager sign-up form leaves on a new landlord account
  DELETE FROM public.user_roles WHERE user_id = auth.uid() AND role::text = 'manager' AND approval_status = 'pending'
    AND NOT EXISTS (SELECT 1 FROM public.properties p WHERE p.manager_id = auth.uid());
  DELETE FROM public.manager_profiles WHERE manager_user_id = auth.uid() AND status = 'pending'
    AND NOT EXISTS (SELECT 1 FROM public.user_roles r WHERE r.user_id = auth.uid() AND r.role::text = 'manager');

  UPDATE public.landlord_invitations SET status = 'accepted', accepted_at = now() WHERE id = v_inv.id;
  RETURN v_inv.id;
END;
$function$;

-- 067: accept_landlord_invitation skipped the invited-email check whenever the JWT carried no email claim (e.g. phone
-- sign-in). The claim now falls back to auth.users.email and a missing or different email is refused.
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

  UPDATE public.landlord_invitations SET status = 'accepted', accepted_at = now() WHERE id = v_inv.id;
  RETURN v_inv.id;
END;
$function$;

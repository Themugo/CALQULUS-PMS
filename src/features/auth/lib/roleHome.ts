/** Where each signed-in role lands. One table so every login page agrees. */
export function roleHomePath(role: string | null | undefined): string | null {
  switch (role) {
    case "agency": return "/agency";
    case "manager": return "/";
    case "landlord": return "/landlord/dashboard";
    case "tenant": return "/portal";
    case "payer": return "/payer";
    case "webhost": return "/webhost";
    default: return null;
  }
}

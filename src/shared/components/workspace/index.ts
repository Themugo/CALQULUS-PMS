/**
 * CALQULUS shared workspace public API.
 * Portal-specific navigation data and business content remain in their feature modules.
 */
export {
  PortalDeskShell,
  PortalDeskLoading,
  type PortalDeskNavGroup,
  type PortalDeskNavItem,
} from "@/shared/components/layout/PortalDeskShell";
export { PageHeader, type PageHeaderProps } from "@/shared/components/layout/PageHeader";
export { BreadcrumbSystem } from "@/shared/components/layout/BreadcrumbSystem";
export { EmptyState, type EmptyStateProps } from "@/shared/components/ui/empty-state";
export { ErrorState, type ErrorStateProps } from "@/shared/components/ui/error-state";
export { LoadingState, type LoadingStateProps } from "@/shared/components/ui/loading-state";
export { Skeleton } from "@/shared/components/ui/skeleton";
export { Card, CardContent, CardDescription, CardFooter, CardHeader, CardTitle } from "@/shared/components/ui/card";
export { Alert, AlertDescription, AlertTitle } from "@/shared/components/ui/alert";
export { Button } from "@/shared/components/ui/button";
export { Badge } from "@/shared/components/ui/badge";
export { Table, TableBody, TableCaption, TableCell, TableHead, TableHeader, TableRow } from "@/shared/components/ui/table";
export { Tabs, TabsContent, TabsList, TabsTrigger } from "@/shared/components/ui/tabs";
export { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle, DialogTrigger } from "@/shared/components/ui/dialog";
export { Drawer, DrawerContent, DrawerDescription, DrawerFooter, DrawerHeader, DrawerTitle, DrawerTrigger } from "@/shared/components/ui/drawer";

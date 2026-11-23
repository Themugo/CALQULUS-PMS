import AgencyLayout from "@/features/agency/components/AgencyLayout";
import AgencyLandlordStatementPack from "@/features/agency/components/AgencyLandlordStatementPack";
import Statements from "@/features/statements/pages/Statements";

const AgencyStatements = () => (
  <AgencyLayout title="Statements" description="One pack per landlord across all their buildings, then the property statements.">
    <AgencyLandlordStatementPack />
    <Statements />
  </AgencyLayout>
);

export default AgencyStatements;

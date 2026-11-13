{ mkDerivation, aeson, async, base, bytestring, containers, lib
, process, stm, tasty, tasty-hunit, tasty-quickcheck, text
}:
mkDerivation {
  pname = "agent-client-protocol";
  version = "0.1.0.0";
  src = ./.;
  libraryHaskellDepends = [
    aeson async base bytestring containers process stm text
  ];
  testHaskellDepends = [
    aeson async base bytestring containers stm tasty tasty-hunit
    tasty-quickcheck text
  ];
  description = "The Agent Client Protocol (ACP) for clients and agents";
  license = lib.meta.getLicenseFromSpdxId "MIT";
}

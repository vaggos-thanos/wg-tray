using System;
namespace WGTray {
 // Only protocol-generated text may be offered for clipboard diagnostics.
 internal sealed class AdminResult : Exception {
  const string Prefix="WG Tray 0.5.0 / ";
  AdminResult(string message):base(Prefix+message){}
  public static AdminResult Launch(string action,int code){
   return new AdminResult(action+(code==1223?" / UAC cancelled (1223). No helper ran.":" / PowerShell launch failed (Windows "+code+")."));
  }
  public static AdminResult Timeout(string action){
   return new AdminResult(action+" / helper timeout. Check WireGuard service status before retrying.");
  }
  public static AdminResult Exit(string action,int code){
   if(code<1010000000||code>=1610000000)
    return new AdminResult(action+" / PowerShell exit "+code+". No stage reported. Check script policy, then repair WG Tray if needed.");
   int phase=(code-1000000000)/10000000,line=(code/10000)%1000,native=code%10000;
   bool cleanup=phase>=40;
   if(cleanup)phase-=40;
   string description;
   switch(phase){
    case 1:description="Check administrator token and profile name";break;
    case 2:description="Protected directory check. Check WG Tray installation permissions";break;
    case 3:description="WireGuard signature or installation. Check the signed client";break;
    case 4:description="Service ownership or state. Check for an existing tunnel with the same name and boot settings";break;
    case 5:description="Read or validate staged .conf. Check standard WireGuard fields and file access";break;
    case 6:description="Protected destination already present or unsafe. Do not delete it manually";break;
    case 7:description="Register owner in HKLM";break;
    case 8:description="Write protected configuration";break;
    case 9:description="Verify installed service path. Check WireGuard log and current service state";break;
    case 10:description="WireGuard install/start. Check the official WireGuard log and service state";break;
    case 11:description="WireGuard uninstall service";break;
    case 12:description="Set service startup type";break;
    case 13:description="Start tunnel service. Check the WireGuard log";break;
    case 14:description="Read service permissions";break;
    case 15:description="Parse or extend service permissions";break;
    case 16:description="Write service permissions";break;
    case 17:description="Verify official profile or link registration. Check Sync WireGuard";break;
    case 18:description="Recovery refused. Check service ownership, status and configuration match";break;
    case 20:description="Stop tunnel service";break;
    default:description="Service management";break;
   }
   return new AdminResult(action+" / E"+phase+" L"+line+(native==0?"":native==9999?" / exit out of range":" / code "+native)+"\r\n"+description+"."+
    (cleanup?"\r\nRollback unconfirmed. Check service status and startup before retrying.":""));
  }
 }
}

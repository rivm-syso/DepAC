!------------------------------------------------------------------------------
! Module:     m_version
! Author:     Marte Voorneveld, RIVM
! Description:
!   This module provides version and build date information for the DepAC
!   atmospheric deposition model. The VERSION should match the VERSION file
!   (part of the test suite).
!------------------------------------------------------------------------------
module m_version
  implicit none
  public
  ! SHOULD BE THE SAME AS VERSION file
  character(len=*), parameter :: VERSION = "5.0.7"
    character(len=*), parameter :: BUILD_DATE = "2026-12-03"
end module m_version

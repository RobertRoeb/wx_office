// Entering wxoffice-mcp in the settings of the agents, see README.md.

#ifndef WXOFFICE_MCP_SETUP_H
#define WXOFFICE_MCP_SETUP_H

#include <wx/arrstr.h>

// Whether the arguments of the program (without its name) are for RunSetup().
bool IsSetup( const wxArrayString &arguments );

// Does --status, --install AGENT or --uninstall AGENT and prints the result as
// JSON. Returns the exit code.
int RunSetup( const wxArrayString &arguments );

#endif

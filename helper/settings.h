// The settings of agents as text: finding, adding and removing the entry of
// wxoffice. All other characters stay as they are, and what is not understood
// for certain is refused.

#ifndef WXOFFICE_MCP_SETTINGS_H
#define WXOFFICE_MCP_SETTINGS_H

#include <string>

// Why something was not done: a code for wxoffice, and words for people.
struct SetupError
{
    std::string code;
    std::string message;
};

// One kind of settings. All methods throw a SetupError.
class Settings
{
public:
    virtual ~Settings() = default;

    // The program that the entry of wxoffice starts, empty if there is no
    // entry, "?" if it is not understood.
    virtual std::string Program( const std::string &text ) const = 0;

    // The settings with an entry for the program; in one that is there already
    // only the program is changed.
    virtual std::string With( std::string text, const std::string &program ) const = 0;

    // The settings without the entry.
    virtual std::string Without( const std::string &text ) const = 0;
};

const Settings &JsonServers();          // {"mcpServers": {"wxoffice": {"command": …}}}
const Settings &CopilotServers();       // the same with type and tools
const Settings &JanServers();           // the same with "active"
const Settings &TomlServers();          // [mcp_servers.wxoffice], ChatGPT and Codex
const Settings &GooseExtensions();      // YAML, extensions: wxoffice:

// The text in quotes for JSON, TOML and YAML.
std::string Quoted( const std::string &text );

// A value of the outermost object of JSON if it is a string, else empty.
std::string JsonString( const std::string &text, const std::string &name );

#endif

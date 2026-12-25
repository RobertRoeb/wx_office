// Entering wxoffice-mcp in the settings of the agents, see README.md.
//
// The settings belong to other programs and may hold other servers, passwords
// and whatever else. So nothing but the entry "wxoffice" is touched: the file
// is not written anew from what was understood of it, all other characters stay
// as they are. A file that is not understood is left alone.

#include "setup.h"
#include "settings.h"

#include <wx/wx.h>
#include <wx/ffile.h>
#include <wx/filename.h>
#include <wx/stdpaths.h>
#include <wx/utils.h>

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

#ifndef __WINDOWS__
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif

namespace fs = std::filesystem;


// ----------------------------------------------------------------------------
// Files
// ----------------------------------------------------------------------------

static fs::path ToPath( const wxString &path )
{
#ifdef __WINDOWS__
    return fs::path( path.ToStdWstring() );
#else
    return fs::path( path.ToStdString( wxConvUTF8 ) );
#endif
}

static wxString FromPath( const fs::path &path )
{
#ifdef __WINDOWS__
    return wxString( path.wstring() );
#else
    return wxString::FromUTF8( path.string() );
#endif
}

static std::string Utf8( const wxString &text )
{
    return text.ToStdString( wxConvUTF8 );
}

static std::string ReadSettings( const fs::path &path )
{
    if (!fs::exists( path )) return std::string();
    const wxLogNull quiet;
    wxFFile file( FromPath( path ), "rb" );
    std::string text;
    if (file.IsOpened())
    {
        char buffer[65536];
        while (size_t count = file.Read( buffer, sizeof(buffer) )) text.append( buffer, count );
    }
    if (!file.IsOpened() || file.Error()) throw SetupError{ "not_readable", "the settings cannot be read" };
    return text;
}

// A new file with the rights of another one: the settings may hold passwords.
static void WriteNew( const fs::path &path, const std::string &text, const fs::path &like )
{
    bool done = false;
    fs::remove( path );
#ifdef __WINDOWS__
    // (the rights come from the folder)
    wxFFile file( FromPath( path ), "wb" );
    done = file.IsOpened() && file.Write( text.data(), text.size() ) == text.size() && file.Close();
#else
    struct stat info;
    const mode_t mode = stat( like.c_str(), &info ) == 0 ? info.st_mode & 0777 : 0600;
    const int file = open( path.c_str(), O_WRONLY | O_CREAT | O_EXCL, 0600 );
    if (file >= 0)
    {
        done = fchmod( file, mode ) == 0;
        for (size_t i = 0; done && i < text.size();)
        {
            const ssize_t count = write( file, text.data() + i, text.size() - i );
            if (count <= 0) done = false;
            else i += count;
        }
        done = fsync( file ) == 0 && done;
        done = close( file ) == 0 && done;
    }
#endif
    if (done) return;
    std::error_code ignored;
    fs::remove( path, ignored );
    throw SetupError{ "not_writable", "the settings cannot be written" };
}

// Replaces the settings at once, not in steps; the old ones stay beside them.
static void WriteSettings( fs::path path, const std::string &before, const std::string &after )
{
    if (before == after) return;
    fs::create_directories( path.parent_path() );
    // (a link, e.g. to a folder with all settings of the user, stays one)
    if (fs::exists( path )) path = fs::canonical( path );
    fs::path copy = path, next = path;
    copy += ".before-wxoffice";
    next += ".wxoffice-new";
    if (!before.empty()) WriteNew( copy, before, path );
    WriteNew( next, after, path );
    if (ReadSettings( path ) != before)
    {
        fs::remove( next );
        throw SetupError{ "changed", "the settings have just been changed by another program" };
    }
    fs::rename( next, path );
}

// ----------------------------------------------------------------------------
// The agents
// ----------------------------------------------------------------------------

struct Agent
{
    const char *id;
    const char *name;
    const Settings &(*settings)();
    // the settings are only there after its first start, which must not miss them
    bool needsStart;
};

static const Agent AGENTS[] = {
    { "claude-desktop", "Claude Desktop", JsonServers, false },
    { "claude-code", "Claude Code", JsonServers, false },
    { "chatgpt", "ChatGPT", TomlServers, false },
    { "copilot", "GitHub Copilot", CopilotServers, false },
    { "goose", "Goose", GooseExtensions, true },
    { "jan", "Jan", JanServers, true },
};

static wxString Variable( const wxString &name )
{
    wxString value;
    wxGetEnv( name, &value );
    return value;
}

static fs::path Home()
{
#ifdef __WINDOWS__
    const wxString home = Variable( "USERPROFILE" );
#else
    const wxString home = Variable( "HOME" );
#endif
    if (home.empty()) throw SetupError{ "no_home", "the folder of the user is not known" };
    return ToPath( home );
}

// Where programs keep their data for the user.
static fs::path DataHome()
{
#if defined(__WINDOWS__)
    return ToPath( Variable( "APPDATA" ) );
#elif defined(__APPLE__)
    return Home() / "Library" / "Application Support";
#else
    const wxString data = Variable( "XDG_DATA_HOME" );
    return data.StartsWith( "/" ) ? ToPath( data ) : Home() / ".local" / "share";
#endif
}

// Where programs keep their settings, on Linux.
static fs::path ConfigHome()
{
    const wxString config = Variable( "XDG_CONFIG_HOME" );
    return config.StartsWith( "/" ) ? ToPath( config ) : Home() / ".config";
}

// The folder in a variable, else the other one.
static fs::path FolderIn( const wxString &name, const fs::path &other )
{
    const wxString folder = Variable( name );
    return folder.empty() ? other : ToPath( folder );
}

static fs::path SettingsPath( const std::string &id )
{
    if (id == "claude-desktop")
    {
#if defined(__WINDOWS__) || defined(__APPLE__)
        return DataHome() / "Claude" / "claude_desktop_config.json";
#else
        return ConfigHome() / "Claude" / "claude_desktop_config.json";
#endif
    }
    if (id == "claude-code") return Home() / ".claude.json";
    // the program ChatGPT for the desktop shares them with Codex
    if (id == "chatgpt") return FolderIn( "CODEX_HOME", Home() / ".codex" ) / "config.toml";
    if (id == "goose")
    {
#ifdef __WINDOWS__
        return DataHome() / "Block" / "goose" / "config" / "config.yaml";
#else
        return ConfigHome() / "goose" / "config.yaml";
#endif
    }
    if (id == "jan")
    {
        // (the user can have moved the folder)
        fs::path data = DataHome() / "Jan" / "data";
        const std::string moved = JsonString( ReadSettings( DataHome() / "Jan" / "settings.json" ), "data_folder" );
        if (!moved.empty()) data = ToPath( wxString::FromUTF8( moved ) );
        return FolderIn( "JAN_DATA_FOLDER", data ) / "mcp_config.json";
    }
    return FolderIn( "COPILOT_HOME", Home() / ".copilot" ) / "mcp-config.json";
}

// The program with this name, empty if it is not found. A program started from
// the desktop has not the PATH of the terminal, so usual places are looked at, too.
static wxString FindProgram( const wxString &name )
{
    wxPathList folders;
    folders.AddEnvList( "PATH" );
    const wxString home = FromPath( Home() );
#ifdef __WINDOWS__
    folders.Add( home + "\\.local\\bin" );
    folders.Add( Variable( "APPDATA" ) + "\\npm" );
    const wxString endings[] = { ".exe", ".cmd" };
#else
    folders.Add( home + "/.local/bin" );
    folders.Add( home + "/.claude/local" );
    folders.Add( home + "/.npm-global/bin" );
    folders.Add( "/opt/homebrew/bin" );
    folders.Add( "/usr/local/bin" );
    const wxString endings[] = { "" };
#endif
    for (const wxString &ending : endings)
    {
        const wxString path = folders.FindAbsoluteValidPath( name + ending );
        if (!path.empty() && wxFileName::IsFileExecutable( path )) return path;
    }
    return wxString();
}

static bool IsFound( const std::string &id )
{
    const fs::path settings = SettingsPath( id );
    if (id == "claude-desktop") return fs::exists( settings.parent_path() );
    if (id == "claude-code") return fs::exists( settings ) || !FindProgram( "claude" ).empty();
    if (id == "chatgpt")
        return fs::exists( settings.parent_path() ) || fs::exists( "/Applications/ChatGPT.app" ) || !FindProgram( "codex" ).empty();
    if (id == "goose")
        return fs::exists( settings.parent_path() ) || fs::exists( "/Applications/Goose.app" ) || !FindProgram( "goose" ).empty();
    if (id == "jan")
        return fs::exists( settings.parent_path() ) || fs::exists( "/Applications/Jan.app" );
    // the settings of Copilot are for its program in the terminal and for VS Code
    return fs::exists( settings.parent_path() ) || fs::exists( Home() / ".vscode" ) || !FindProgram( "copilot" ).empty();
}

static wxString OwnProgram()
{
    return wxStandardPaths::Get().GetExecutablePath();
}

static const wxString CLAUDE_REMOVE = "mcp remove --scope user wxoffice";

static wxString ClaudeAdd()
{
    return "mcp add --scope user wxoffice -- \"" + OwnProgram() + "\"";
}

// Runs a command of Claude Code, which changes its settings all the time: they
// are not written here.
static void RunClaude( const wxString &claude, const wxString &command )
{
    wxArrayString output, errors;
    const wxLogNull quiet;
    const long code = wxExecute( "\"" + claude + "\" " + command, output, errors, wxEXEC_SYNC | wxEXEC_NOEVENTS );
    if (code == 0) return;
    const wxString text = wxJoin( errors.empty() ? output : errors, ' ', '\0' );
    throw SetupError{ "claude_failed", "Claude Code: " + Utf8( text.Left( 500 ) ) };
}

// {"id", "name", "found", "state", ...}; the state is "none", "ready", or
// "other" if another program is entered, e.g. since wxoffice was moved.
static std::string Status( const Agent &agent )
{
    std::string result = "{\"id\":" + Quoted( agent.id ) + ",\"name\":" + Quoted( agent.name );
    try
    {
        const std::string id = agent.id;
        const fs::path path = SettingsPath( id );
        result += std::string( ",\"found\":" ) + (IsFound( id ) ? "true" : "false");
        result += ",\"settings\":" + Quoted( Utf8( FromPath( path ) ) );
        // what to type if it cannot be done from here
        if (id == "claude-code" && FindProgram( "claude" ).empty())
            result += ",\"command\":" + Quoted( Utf8( "claude " + ClaudeAdd() ) );
        const std::string program = agent.settings().Program( ReadSettings( path ) );
        const char *state = program.empty() ? "none" : program == Utf8( OwnProgram() ) ? "ready" : "other";
        result += ",\"state\":" + Quoted( state );
        if (!program.empty()) result += ",\"program\":" + Quoted( program );
    }
    catch (const SetupError &error)
    {
        result += ",\"error\":" + Quoted( error.code ) + ",\"message\":" + Quoted( error.message );
    }
    return result + "}";
}

static void Change( const Agent &agent, bool install )
{
    const std::string id = agent.id;
    const Settings &settings = agent.settings();
    const std::string program = Utf8( OwnProgram() );
    // a disk image, or where macOS runs a program that was not installed
    if (install && (program.compare( 0, 9, "/Volumes/" ) == 0 || program.find( "/AppTranslocation/" ) != std::string::npos))
        throw SetupError{ "not_installed", "wxoffice must be installed first, e.g. in the folder Applications" };

    const fs::path path = SettingsPath( id );
    const std::string before = ReadSettings( path );
    const std::string entered = settings.Program( before );
    if (install ? entered == program : entered.empty()) return;
    if (install && !IsFound( id )) throw SetupError{ "not_found", "this agent is not on this computer" };
    if (id == "claude-code")
    {
        const wxString claude = FindProgram( "claude" );
        if (claude.empty()) throw SetupError{ "no_claude", "the program claude was not found" };
        if (entered == "?") throw SetupError{ "other_entry", "the settings have another server with the name wxoffice" };
        if (!entered.empty()) RunClaude( claude, CLAUDE_REMOVE );
        if (install) RunClaude( claude, ClaudeAdd() );
        return;
    }
    if (!install && entered == "?")
        throw SetupError{ "other_entry", "the settings have another server with the name wxoffice" };
    if (install && agent.needsStart && !fs::exists( path ))
        throw SetupError{ "not_started", "start this agent once before" };
    const std::string after = install ? settings.With( before, program ) : settings.Without( before );
    if (settings.Program( after ) != (install ? program : std::string()))
        throw SetupError{ "not_understood", "the settings are not understood" };
    WriteSettings( path, before, after );
}

// ----------------------------------------------------------------------------
// The commands
// ----------------------------------------------------------------------------

bool IsSetup( const wxArrayString &arguments )
{
    if (arguments.size() == 1) return arguments[0] == "--status";
    return arguments.size() == 2 && (arguments[0] == "--install" || arguments[0] == "--uninstall");
}

int RunSetup( const wxArrayString &arguments )
{
    // wxoffice waits for this program: it ends, even if Claude Code does not
    std::thread( [] { std::this_thread::sleep_for( std::chrono::seconds( 20 ) ); std::_Exit( 3 ); } ).detach();

    std::string result;
    int code = 0;
    const Agent *agent = nullptr;
    try
    {
        if (arguments.size() == 1)
        {
            for (const Agent &one : AGENTS)
                result += (result.empty() ? "{\"agents\":[\n" : ",\n") + Status( one );
            result += "\n]}";
        }
        else
        {
            for (const Agent &one : AGENTS)
                if (arguments[1] == one.id) agent = &one;
            if (!agent) throw SetupError{ "unknown", "known agents: claude-desktop, claude-code, chatgpt, copilot, goose, jan" };
            Change( *agent, arguments[0] == "--install" );
            result = Status( *agent );
        }
    }
    catch (const SetupError &error)
    {
        result = "{\"error\":" + Quoted( error.code ) + ",\"message\":" + Quoted( error.message ) + "}";
        code = 1;
    }
    catch (const std::exception &error)
    {
        result = "{\"error\":\"not_writable\",\"message\":" + Quoted( error.what() ) + "}";
        code = 1;
    }
    std::fwrite( result.data(), 1, result.size(), stdout );
    std::fputc( '\n', stdout );
    return code;
}

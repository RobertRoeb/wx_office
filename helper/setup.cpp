// Entering wxoffice-mcp in the settings of the agents, see README.md.
//
// The settings belong to other programs and may hold other servers, passwords
// and whatever else. So nothing but the entry "wxoffice" is touched: the file
// is not written anew from what was understood of it, all other characters stay
// as they are. A file that is not plain JSON is left alone.

#include "setup.h"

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

// Why something was not done: a code for wxoffice, and words for people.
struct SetupError
{
    std::string code;
    std::string message;
};

// ----------------------------------------------------------------------------
// JSON: where the members of an object are in the text
// ----------------------------------------------------------------------------

struct JsonMember
{
    std::string name;
    size_t start, value, end;       // of the name, of the value, after the value
};

class JsonText
{
public:
    explicit JsonText( const std::string &text ) : m_text( text )
    {
        // (a byte order mark)
        m_start = text.compare( 0, 3, "\xEF\xBB\xBF" ) == 0 ? 3 : 0;
        m_start = Space( m_start );
        if (m_start == text.size()) return;
        const size_t end = Value( m_start, 0, nullptr );
        if (Space( end ) != text.size()) Fail();
    }

    bool IsEmpty() const { return m_start == m_text.size(); }
    size_t GetStart() const { return m_start; }

    // The members of the object at position i.
    std::vector<JsonMember> Members( size_t i ) const
    {
        std::vector<JsonMember> result;
        if (At( i ) != '{') Fail();
        Value( i, 0, &result );
        return result;
    }

    // The string at position i, empty if there is none.
    std::string String( size_t i ) const
    {
        std::string result;
        if (At( i ) == '"') Text( i, &result );
        return result;
    }

    char At( size_t i ) const { return i < m_text.size() ? m_text[i] : '\0'; }

private:
    [[noreturn]] static void Fail()
    {
        throw SetupError{ "not_understood", "the settings are not plain JSON" };
    }

    size_t Space( size_t i ) const
    {
        while (i < m_text.size() && (m_text[i] == ' ' || m_text[i] == '\t' || m_text[i] == '\r' || m_text[i] == '\n')) i++;
        return i;
    }

    static void AddUtf8( std::string &s, unsigned c )
    {
        if (c < 0x80) s += char( c );
        else if (c < 0x800) { s += char( 0xC0 | c >> 6 ); s += char( 0x80 | (c & 63) ); }
        else if (c < 0x10000) { s += char( 0xE0 | c >> 12 ); s += char( 0x80 | (c >> 6 & 63) ); s += char( 0x80 | (c & 63) ); }
        else { s += char( 0xF0 | c >> 18 ); s += char( 0x80 | (c >> 12 & 63) ); s += char( 0x80 | (c >> 6 & 63) ); s += char( 0x80 | (c & 63) ); }
    }

    unsigned Hex( size_t i ) const
    {
        unsigned result = 0;
        for (size_t k = i; k < i + 4; k++)
        {
            const char c = At( k );
            if (c >= '0' && c <= '9') result = result * 16 + (c - '0');
            else if (c >= 'a' && c <= 'f') result = result * 16 + (c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') result = result * 16 + (c - 'A' + 10);
            else Fail();
        }
        return result;
    }

    // The string at i, returns the position after it.
    size_t Text( size_t i, std::string *result ) const
    {
        if (At( i ) != '"') Fail();
        for (i++; At( i ) != '"'; i++)
        {
            const char c = At( i );
            if (static_cast<unsigned char>( c ) < 0x20) Fail();      // (the end, too)
            if (c != '\\')
            {
                if (result) *result += c;
                continue;
            }
            const char e = At( ++i );
            if (e == 'u')
            {
                unsigned code = Hex( i + 1 );
                i += 4;
                if (code >= 0xD800 && code < 0xDC00 && At( i + 1 ) == '\\' && At( i + 2 ) == 'u')
                {
                    code = 0x10000 + ((code - 0xD800) << 10) + (Hex( i + 3 ) & 0x3FF);
                    i += 6;
                }
                if (result) AddUtf8( *result, code );
                continue;
            }
            static const std::string from = "\"\\/bfnrt", to = "\"\\/\b\f\n\r\t";
            const size_t k = e ? from.find( e ) : std::string::npos;
            if (k == std::string::npos) Fail();
            if (result) *result += to[k];
        }
        return i + 1;
    }

    // The value at i, returns the position after it. The members of the
    // outermost object go to members.
    size_t Value( size_t i, int depth, std::vector<JsonMember> *members ) const
    {
        if (depth > 200) Fail();
        const char c = At( i );
        if (c == '"') return Text( i, nullptr );
        if (c == '{' || c == '[')
        {
            const char close = c == '{' ? '}' : ']';
            i = Space( i + 1 );
            if (At( i ) == close) return i + 1;
            while (true)
            {
                JsonMember member = { std::string(), i, i, i };
                if (c == '{')
                {
                    i = Space( Text( i, &member.name ) );
                    if (At( i ) != ':') Fail();
                    member.value = Space( i + 1 );
                }
                member.end = Value( member.value, depth + 1, nullptr );
                if (members) members->push_back( member );
                i = Space( member.end );
                if (At( i ) == close) return i + 1;
                if (At( i ) != ',') Fail();
                i = Space( i + 1 );
            }
        }
        for (const char *word : { "true", "false", "null" })
            if (m_text.compare( i, strlen( word ), word ) == 0) return i + strlen( word );
        // (numbers are not looked at closely)
        size_t end = m_text.find_first_not_of( "+-.0123456789eE", i );
        if (end == std::string::npos) end = m_text.size();
        if (end == i) Fail();
        return end;
    }

    const std::string &m_text;
    size_t m_start;
};

static std::string Quoted( const std::string &text )
{
    std::string result = "\"";
    for (const char c : text)
    {
        char buffer[8];
        if (c == '"' || c == '\\') { result += '\\'; result += c; }
        else if (static_cast<unsigned char>( c ) < 0x20)
        {
            snprintf( buffer, sizeof(buffer), "\\u%04x", c );
            result += buffer;
        }
        else result += c;
    }
    return result + "\"";
}

// The member of this name, null if there is none. Which one of two counts is
// not known.
static const JsonMember *Find( const std::vector<JsonMember> &members, const std::string &name )
{
    const JsonMember *result = nullptr;
    for (const JsonMember &member : members)
    {
        if (member.name != name) continue;
        if (result) throw SetupError{ "not_understood", "the settings have \"" + name + "\" twice" };
        result = &member;
    }
    return result;
}

// Adds a member at the end of the object at position i, laid out like the
// member before it. The value is a list of lines, the first without indent.
static std::string AddMember( const std::string &text, size_t i, const std::string &name, const std::vector<std::string> &value )
{
    const std::vector<JsonMember> members = JsonText( text ).Members( i );
    const std::string line = text.find( "\r\n" ) != std::string::npos ? "\r\n" : "\n";
    auto indentAt = [&text]( size_t position )
    {
        size_t start = text.rfind( '\n', position );
        start = start == std::string::npos ? 0 : start + 1;
        const size_t end = text.find_first_not_of( " \t", start );
        return text.substr( start, end - start );
    };
    std::string indent = indentAt( i );
    std::string unit = "  ";
    if (!members.empty())
    {
        const std::string own = indentAt( members.back().start );
        if (own.size() > indent.size()) unit = own.substr( indent.size() );
    }
    const std::string end = line + indent;
    indent += unit;

    std::string added = line + indent + Quoted( name ) + ": ";
    for (size_t k = 0; k < value.size(); k++)
        added += (k ? line + indent : std::string()) + value[k];
    if (members.empty())
    {
        const size_t close = text.find( '}', i );
        return text.substr( 0, i + 1 ) + added + end + text.substr( close );
    }
    const size_t last = members.back().end;
    // (the closing brace may be in the line of the last member)
    const size_t close = text.find( '}', last );
    const bool sameLine = text.find( '\n', last ) > close;
    return text.substr( 0, last ) + "," + added + (sameLine ? end + text.substr( close ) : text.substr( last ));
}

static const char *const SERVERS = "mcpServers";
static const char *const NAME = "wxoffice";

// Where the entry of wxoffice is; false if there is none.
static bool FindEntry( const std::string &text, JsonMember &entry )
{
    const JsonText json( text );
    if (json.IsEmpty()) return false;
    const std::vector<JsonMember> root = json.Members( json.GetStart() );
    const JsonMember *servers = Find( root, SERVERS );
    if (!servers) return false;
    const std::vector<JsonMember> members = json.Members( servers->value );
    const JsonMember *found = Find( members, NAME );
    if (found) entry = *found;
    return found != nullptr;
}

// The program that the entry of wxoffice starts, empty if there is no entry.
static std::string EntryProgram( const std::string &text )
{
    JsonMember entry;
    if (!FindEntry( text, entry )) return std::string();
    const JsonText json( text );
    if (json.At( entry.value ) != '{') return "?";
    const std::vector<JsonMember> members = json.Members( entry.value );
    const JsonMember *command = Find( members, "command" );
    const std::string program = command ? json.String( command->value ) : std::string();
    return program.empty() ? "?" : program;
}

static std::string WithEntry( std::string text, const std::string &program, bool copilot )
{
    std::vector<std::string> value = { "{", "  \"command\": " + Quoted( program ), "}" };
    if (copilot)
        value = { "{", "  \"type\": \"stdio\",", "  \"command\": " + Quoted( program ) + ",", "  \"args\": [],",
                  "  \"tools\": [\"*\"]", "}" };
    if (JsonText( text ).IsEmpty()) text = "{}\n";

    JsonMember entry;
    if (FindEntry( text, entry ))
    {
        // what the user has added to the entry stays
        const JsonText json( text );
        if (json.At( entry.value ) == '{')
        {
            const std::vector<JsonMember> members = json.Members( entry.value );
            if (const JsonMember *command = Find( members, "command" ))
                return text.substr( 0, command->value ) + Quoted( program ) + text.substr( command->end );
        }
        // (another kind of server under this name)
        throw SetupError{ "other_entry", "the settings have another server with the name wxoffice" };
    }
    size_t start = JsonText( text ).GetStart();
    std::vector<JsonMember> root = JsonText( text ).Members( start );
    if (!Find( root, SERVERS ))
    {
        text = AddMember( text, start, SERVERS, { "{}" } );
        root = JsonText( text ).Members( start );
    }
    return AddMember( text, Find( root, SERVERS )->value, NAME, value );
}

static std::string WithoutEntry( const std::string &text )
{
    JsonMember entry;
    if (!FindEntry( text, entry )) return text;
    // with the comma before it, or if it is the first one that after it
    const std::string space = " \t\r\n";
    const size_t before = text.find_last_not_of( space, entry.start - 1 );
    const size_t after = text.find_first_not_of( space, entry.end );
    if (text[before] == ',') return text.substr( 0, before ) + text.substr( entry.end );
    if (text[after] == ',')
        return text.substr( 0, entry.start ) + text.substr( text.find_first_not_of( space, after + 1 ) );
    return text.substr( 0, before + 1 ) + text.substr( after );
}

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
    JsonText check( after );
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
};

static const Agent AGENTS[] = {
    { "claude-desktop", "Claude Desktop" },
    { "claude-code", "Claude Code" },
    { "copilot", "GitHub Copilot" },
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

static fs::path SettingsPath( const std::string &id )
{
    if (id == "claude-desktop")
    {
#if defined(__WINDOWS__)
        return ToPath( Variable( "APPDATA" ) ) / "Claude" / "claude_desktop_config.json";
#elif defined(__APPLE__)
        return Home() / "Library" / "Application Support" / "Claude" / "claude_desktop_config.json";
#else
        const wxString config = Variable( "XDG_CONFIG_HOME" );
        return (config.StartsWith( "/" ) ? ToPath( config ) : Home() / ".config") / "Claude" / "claude_desktop_config.json";
#endif
    }
    if (id == "claude-code") return Home() / ".claude.json";
    const wxString copilot = Variable( "COPILOT_HOME" );
    return (copilot.empty() ? Home() / ".copilot" : ToPath( copilot )) / "mcp-config.json";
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
        const std::string program = EntryProgram( ReadSettings( path ) );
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

static void Change( const std::string &id, bool install )
{
    const std::string program = Utf8( OwnProgram() );
    // a disk image, or where macOS runs a program that was not installed
    if (install && (program.compare( 0, 9, "/Volumes/" ) == 0 || program.find( "/AppTranslocation/" ) != std::string::npos))
        throw SetupError{ "not_installed", "wxoffice must be installed first, e.g. in the folder Applications" };

    const fs::path path = SettingsPath( id );
    const std::string before = ReadSettings( path );
    const std::string entered = EntryProgram( before );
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
    WriteSettings( path, before, install ? WithEntry( before, program, id == "copilot" ) : WithoutEntry( before ) );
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
            if (!agent) throw SetupError{ "unknown", "known agents: claude-desktop, claude-code, copilot" };
            Change( agent->id, arguments[0] == "--install" );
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

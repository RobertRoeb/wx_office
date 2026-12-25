// The settings of agents as text, see settings.h.

#include "settings.h"

#include <cstdio>
#include <cstring>
#include <vector>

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

std::string Quoted( const std::string &text )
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

static const char *const NAME = "wxoffice";

[[noreturn]] static void OtherEntry()
{
    throw SetupError{ "other_entry", "the settings have another server with the name wxoffice" };
}

class JsonSettings: public Settings
{
public:
    // entry: the members beside "command", {"\"type\": \"stdio\""}
    explicit JsonSettings( const std::vector<std::string> &before = {}, const std::vector<std::string> &after = {} )
        : m_before( before ), m_after( after ) {}

    std::string Program( const std::string &text ) const override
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

    std::string With( std::string text, const std::string &program ) const override
    {
        if (JsonText( text ).IsEmpty()) text = "{}\n";
        JsonMember entry;
        if (FindEntry( text, entry ))
        {
            // what the user has added to the entry stays
            const JsonText json( text );
            if (json.At( entry.value ) != '{') OtherEntry();
            const std::vector<JsonMember> members = json.Members( entry.value );
            const JsonMember *command = Find( members, "command" );
            if (!command) OtherEntry();
            return text.substr( 0, command->value ) + Quoted( program ) + text.substr( command->end );
        }
        std::vector<std::string> members = m_before;
        members.push_back( "\"command\": " + Quoted( program ) );
        members.insert( members.end(), m_after.begin(), m_after.end() );
        std::vector<std::string> value = { "{" };
        for (size_t i = 0; i < members.size(); i++)
            value.push_back( "  " + members[i] + (i + 1 < members.size() ? "," : "") );
        value.push_back( "}" );

        const size_t start = JsonText( text ).GetStart();
        std::vector<JsonMember> root = JsonText( text ).Members( start );
        if (!Find( root, SERVERS ))
        {
            text = AddMember( text, start, SERVERS, { "{}" } );
            root = JsonText( text ).Members( start );
        }
        return AddMember( text, Find( root, SERVERS )->value, NAME, value );
    }

    std::string Without( const std::string &text ) const override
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

private:
    static constexpr const char *SERVERS = "mcpServers";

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

    std::vector<std::string> m_before, m_after;
};

// ----------------------------------------------------------------------------
// TOML and YAML: lines
// ----------------------------------------------------------------------------

static std::string Trim( const std::string &text )
{
    const size_t start = text.find_first_not_of( " \t\r\n" );
    return start == std::string::npos ? std::string() : text.substr( start, text.find_last_not_of( " \t\r\n" ) - start + 1 );
}

// The lines with their ends.
static std::vector<std::string> Lines( const std::string &text )
{
    std::vector<std::string> result;
    for (size_t i = 0; i < text.size();)
    {
        const size_t end = text.find( '\n', i );
        const size_t next = end == std::string::npos ? text.size() : end + 1;
        result.push_back( text.substr( i, next - i ) );
        i = next;
    }
    return result;
}

static std::string Joined( const std::vector<std::string> &lines )
{
    std::string result;
    for (const std::string &line : lines) result += line;
    return result;
}

static std::string LineEnd( const std::string &text )
{
    return text.find( "\r\n" ) != std::string::npos ? "\r\n" : "\n";
}

// The string that a value starts with: "…" or '…', or as it is up to a comment.
// "?" if it is something else.
static std::string Scalar( const std::string &value, bool plain )
{
    if (value.empty()) return "?";
    if (value[0] == '"')
    {
        try
        {
            const std::string text = JsonText( value.substr( 0, value.find_last_of( '"' ) + 1 ) ).String( 0 );
            return text.empty() ? "?" : text;
        }
        catch (const SetupError &)
        {
            return "?";
        }
    }
    if (value[0] == '\'')
    {
        const size_t end = value.find( '\'', 1 );
        // ('' is one ' in YAML; not looked at)
        if (end == std::string::npos || end == 1 || value.compare( end, 2, "''" ) == 0) return "?";
        return value.substr( 1, end - 1 );
    }
    if (!plain || strchr( "|>&*!{[%@`", value[0] )) return "?";
    return Trim( value.substr( 0, value.find( " #" ) ) );
}

[[noreturn]] static void NotUnderstood( const char *why )
{
    throw SetupError{ "not_understood", why };
}

// ----------------------------------------------------------------------------
// TOML: [mcp_servers.wxoffice]
// ----------------------------------------------------------------------------

class TomlSettings: public Settings
{
public:
    std::string Program( const std::string &text ) const override
    {
        const std::vector<std::string> lines = Lines( text );
        const std::vector<Table> tables = Tables( lines );
        std::string result;
        for (const Table &table : tables)
        {
            if (!IsEntry( table )) continue;
            if (result.empty()) result = "?";
            const size_t line = table.name.size() == 2 ? Command( lines, table ) : 0;
            if (line) result = Scalar( Trim( lines[line].substr( lines[line].find( '=' ) + 1 ) ), false );
        }
        return result;
    }

    std::string With( std::string text, const std::string &program ) const override
    {
        std::vector<std::string> lines = Lines( text );
        const std::string end = LineEnd( text );
        const std::string command = "command = " + Quoted( program ) + end;
        bool found = false;
        for (const Table &table : Tables( lines ))
        {
            if (!IsEntry( table )) continue;
            found = true;
            const size_t line = table.name.size() == 2 ? Command( lines, table ) : 0;
            if (!line) continue;
            lines[line] = command;
            return Joined( lines );
        }
        if (found) OtherEntry();
        if (!text.empty() && text.back() != '\n') text += end;
        if (!Trim( text ).empty()) text += end;
        return text + "[mcp_servers." + NAME + "]" + end + command;
    }

    std::string Without( const std::string &text ) const override
    {
        std::vector<std::string> lines = Lines( text );
        const std::vector<Table> tables = Tables( lines );
        for (size_t i = tables.size(); i-- > 0;)
        {
            if (!IsEntry( tables[i] )) continue;
            size_t from = tables[i].start, to = tables[i].end;
            // comments before the next table are for that one
            while (to > from + 1 && to < lines.size() && (Trim( lines[to - 1] ).empty() || Trim( lines[to - 1] )[0] == '#')) to--;
            if (to >= lines.size()) while (from > 0 && Trim( lines[from - 1] ).empty()) from--;
            else while (to < tables[i].end && Trim( lines[to] ).empty()) to++;
            lines.erase( lines.begin() + from, lines.begin() + to );
        }
        return Joined( lines );
    }

private:
    struct Table
    {
        std::vector<std::string> name;
        size_t start, end;              // lines, from that of the name
    };

    static bool IsEntry( const Table &table )
    {
        return table.name.size() >= 2 && table.name[0] == "mcp_servers" && table.name[1] == NAME;
    }

    // The parts of a key, a."b.c"; empty if it is not understood.
    static std::vector<std::string> Key( const std::string &text )
    {
        std::vector<std::string> result;
        for (size_t i = 0;;)
        {
            i = text.find_first_not_of( " \t", i );
            if (i == std::string::npos) return {};
            size_t end;
            if (text[i] == '"' || text[i] == '\'')
            {
                end = text.find( text[i], i + 1 );
                if (end == std::string::npos) return {};
                result.push_back( text.substr( i + 1, end - i - 1 ) );
                if (result.back().find( '\\' ) != std::string::npos) return {};
                end++;
            }
            else
            {
                end = text.find_first_of( " \t.", i );
                if (end == std::string::npos) end = text.size();
                if (end == i) return {};
                result.push_back( text.substr( i, end - i ) );
            }
            i = text.find_first_not_of( " \t", end );
            if (i == std::string::npos) return result;
            if (text[i++] != '.') return {};
        }
    }

    // All tables. Text in several lines may look like one: it is passed over.
    static std::vector<Table> Tables( const std::vector<std::string> &lines )
    {
        std::vector<Table> result;
        std::string open;       // """ or ''' while in such a text
        int brackets = 0;       // of a list in several lines
        for (size_t n = 0; n < lines.size(); n++)
        {
            const std::string line = Trim( lines[n] );
            if (open.empty() && brackets == 0 && !line.empty() && line[0] == '[')
            {
                const bool isList = line.compare( 0, 2, "[[" ) == 0;
                const size_t end = HeaderEnd( line, isList ? 2 : 1 );
                const std::vector<std::string> name =
                    end == std::string::npos ? std::vector<std::string>() : Key( line.substr( isList ? 2 : 1, end - (isList ? 2 : 1) ) );
                if (name.empty()) NotUnderstood( "the settings have a table whose name is not understood" );
                if (!result.empty()) result.back().end = n;
                result.push_back( { name, n, lines.size() } );
                if (name.size() == 2 && !isList && IsEntry( result.back() ))
                    for (size_t i = 0; i + 1 < result.size(); i++)
                        if (result[i].name == name) NotUnderstood( "the settings have wxoffice twice" );
                if (isList && name[0] == "mcp_servers") NotUnderstood( "mcp_servers is a list in the settings" );
                continue;
            }
            // the servers written in another way: mcp_servers = {…}, mcp_servers.x.y = …
            if (open.empty() && brackets == 0 && !line.empty() && line[0] != '#')
            {
                const size_t equals = line.find( '=' );
                if (equals == std::string::npos) NotUnderstood( "the settings are not understood" );
                const std::vector<std::string> key = Key( line.substr( 0, equals ) );
                const bool isRoot = result.empty();
                const bool isServers = !isRoot && result.back().name.size() == 1 && result.back().name[0] == "mcp_servers";
                if (!key.empty() && ((isRoot && key[0] == "mcp_servers") || (isServers && key[0] == NAME)))
                    NotUnderstood( "the settings have the servers in a form that is not understood" );
            }
            Scan( line, open, brackets );
        }
        if (!open.empty() || brackets != 0) NotUnderstood( "the settings are not complete" );
        return result;
    }

    static size_t HeaderEnd( const std::string &line, size_t i )
    {
        for (char quote = 0; i < line.size(); i++)
        {
            if (quote) { if (line[i] == quote) quote = 0; }
            else if (line[i] == '"' || line[i] == '\'') quote = line[i];
            else if (line[i] == ']') return i;
        }
        return std::string::npos;
    }

    static void Scan( const std::string &line, std::string &open, int &brackets )
    {
        for (size_t i = 0; i < line.size(); i++)
        {
            if (!open.empty())
            {
                if (open == "\"\"\"" && line[i] == '\\') i++;
                else if (line.compare( i, 3, open ) == 0) { open.clear(); i += 2; }
                continue;
            }
            const char c = line[i];
            if (c == '#') return;
            if (line.compare( i, 3, "\"\"\"" ) == 0 || line.compare( i, 3, "'''" ) == 0)
            {
                open = line.substr( i, 3 );
                i += 2;
            }
            else if (c == '"' || c == '\'')
            {
                for (i++; i < line.size() && line[i] != c; i++)
                    if (c == '"' && line[i] == '\\') i++;
                if (i >= line.size()) NotUnderstood( "the settings have a text without an end" );
            }
            else if (c == '[' || c == '{') brackets++;
            else if (c == ']' || c == '}') brackets--;
        }
    }

    // The line of command, 0 if there is none.
    static size_t Command( const std::vector<std::string> &lines, const Table &table )
    {
        for (size_t i = table.start + 1; i < table.end; i++)
        {
            const size_t equals = lines[i].find( '=' );
            if (equals != std::string::npos && Key( lines[i].substr( 0, equals ) ) == std::vector<std::string>{ "command" }) return i;
        }
        return 0;
    }
};

// ----------------------------------------------------------------------------
// YAML: extensions: wxoffice:, as Goose writes it
// ----------------------------------------------------------------------------

class YamlSettings: public Settings
{
public:
    std::string Program( const std::string &text ) const override
    {
        const std::vector<std::string> lines = Lines( text );
        const Place place = Look( lines );
        if (!place.entry) return std::string();
        const size_t line = Command( lines, place );
        return line ? Scalar( Trim( lines[line].substr( lines[line].find( ':' ) + 1 ) ), true ) : "?";
    }

    std::string With( std::string text, const std::string &program ) const override
    {
        std::vector<std::string> lines = Lines( text );
        const std::string end = LineEnd( text );
        const Place place = Look( lines );
        if (place.entry)
        {
            const size_t line = Command( lines, place );
            if (!line) OtherEntry();
            lines[line] = lines[line].substr( 0, lines[line].find( ':' ) ) + ": " + Quoted( program ) + end;
            return Joined( lines );
        }
        const std::string indent( place.indent, ' ' );
        std::string entry = indent + NAME + ":" + end;
        for (const std::string &line : { std::string( "enabled: true" ), std::string( "type: stdio" ),
                                         std::string( "name: " ) + NAME, std::string( "description: Work in the document that is open in wxoffice" ),
                                         "cmd: " + Quoted( program ), std::string( "args: []" ), std::string( "timeout: 300" ) })
            entry += indent + "  " + line + end;
        if (place.extensions)
        {
            // (as the first one; "extensions: {}" has none)
            lines[place.extensions - 1] = std::string( "extensions:" ) + end + entry;
            return Joined( lines );
        }
        if (!text.empty() && text.back() != '\n') text += end;
        return text + "extensions:" + end + entry;
    }

    std::string Without( const std::string &text ) const override
    {
        std::vector<std::string> lines = Lines( text );
        const Place place = Look( lines );
        if (!place.entry) return text;
        lines.erase( lines.begin() + (place.entry - 1), lines.begin() + place.end );
        // (without a value it is not a list of extensions any more)
        if (place.count == 1) lines[place.extensions - 1] = "extensions: {}" + LineEnd( text );
        return Joined( lines );
    }

private:
    // Lines counted from 1, 0 for none; end is the one after the entry, from 0.
    struct Place
    {
        size_t extensions = 0, entry = 0, end = 0, indent = 2, count = 0;
    };

    static bool IsNothing( const std::string &line )
    {
        const std::string text = Trim( line );
        return text.empty() || text[0] == '#';
    }

    static std::string WithoutComment( const std::string &text )
    {
        return Trim( text.substr( 0, text.find( " #" ) ) );
    }

    static Place Look( const std::vector<std::string> &lines )
    {
        Place result;
        bool inside = false, started = false;
        for (size_t n = 0; n < lines.size(); n++)
        {
            const std::string &line = lines[n];
            if (IsNothing( line )) continue;
            const size_t indent = line.find_first_not_of( ' ' );
            if (line[indent] == '\t') NotUnderstood( "the settings have tabs in front" );
            if (indent == 0)
            {
                inside = false;
                const std::string text = WithoutComment( line );
                if (text == "---" && !started) { started = true; continue; }
                started = true;
                // (a list may be as far left as its name)
                if (text.compare( 0, 2, "- " ) == 0 || text == "-") continue;
                const size_t colon = text.find( ':' );
                if (strchr( "{[%?&*!|>.-", text[0] ) || colon == std::string::npos)
                    NotUnderstood( "the settings are not understood" );
                const std::string name = Trim( text.substr( 0, colon ) );
                if (name == "\"extensions\"" || name == "'extensions'" || (name == "extensions" && result.extensions))
                    NotUnderstood( "the settings have the extensions in a form that is not understood" );
                if (name != "extensions") continue;
                const std::string value = Trim( text.substr( colon + 1 ) );
                if (!value.empty() && value != "{}" && value != "null" && value != "~")
                    NotUnderstood( "the settings have the extensions in a form that is not understood" );
                result.extensions = n + 1;
                inside = value.empty();
                continue;
            }
            if (!inside) continue;
            if (!result.count) result.indent = indent;
            if (indent < result.indent) NotUnderstood( "the settings have extensions that are not in line" );
            if (indent > result.indent) continue;
            result.count++;
            if (result.entry && !result.end) result.end = n;
            const std::string text = WithoutComment( line );
            const std::string name = Trim( text.substr( 0, text.find( ':' ) ) );
            if (name != NAME && name != std::string( "\"" ) + NAME + "\"" && name != std::string( "'" ) + NAME + "'") continue;
            if (result.entry) NotUnderstood( "the settings have wxoffice twice" );
            if (text.back() != ':') OtherEntry();
            result.entry = n + 1;
        }
        if (result.entry && !result.end)
        {
            // up to the next name at the left, without the comments before it
            size_t n = result.entry;
            result.end = n;
            for (; n < lines.size() && (IsNothing( lines[n] ) || lines[n][0] == ' '); n++)
                if (!IsNothing( lines[n] )) result.end = n + 1;
        }
        return result;
    }

    static size_t Command( const std::vector<std::string> &lines, const Place &place )
    {
        size_t own = 0;
        for (size_t n = place.entry; n < place.end; n++)
        {
            if (IsNothing( lines[n] )) continue;
            const size_t indent = lines[n].find_first_not_of( ' ' );
            if (!own) own = indent;
            if (indent == own && lines[n].compare( indent, 4, "cmd:" ) == 0) return n;
        }
        return 0;
    }
};

// ----------------------------------------------------------------------------

const Settings &JsonServers()
{
    static const JsonSettings settings;
    return settings;
}

const Settings &CopilotServers()
{
    static const JsonSettings settings( { "\"type\": \"stdio\"" }, { "\"args\": []", "\"tools\": [\"*\"]" } );
    return settings;
}

const Settings &JanServers()
{
    static const JsonSettings settings( {}, { "\"args\": []", "\"env\": {}", "\"active\": true" } );
    return settings;
}

const Settings &TomlServers()
{
    static const TomlSettings settings;
    return settings;
}

const Settings &GooseExtensions()
{
    static const YamlSettings settings;
    return settings;
}

std::string JsonString( const std::string &text, const std::string &name )
{
    const JsonText json( text );
    if (json.IsEmpty()) return std::string();
    const std::vector<JsonMember> root = json.Members( json.GetStart() );
    const JsonMember *member = Find( root, name );
    return member ? json.String( member->value ) : std::string();
}

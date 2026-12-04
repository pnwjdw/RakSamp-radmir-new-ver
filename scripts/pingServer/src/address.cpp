#include "address.h"

#include <charconv>
#include <cctype>
#include <utility>

namespace
{
    std::string stripScheme(const std::string& value)
    {
        const auto pos = value.find("://");
        return pos == std::string::npos ? value : value.substr(pos + 3);
    }

    bool validHost(const std::string& host)
    {
        if (host.empty())
        {
            return false;
        }

        for (const unsigned char character : host)
        {
            if (!std::isalnum(character) && character != '.' && character != '-' && character != '_' && character != ':')
            {
                return false;
            }
        }

        return true;
    }
}

bool parseEndpoint(const std::string& raw, Endpoint& endpoint)
{
    std::string value = stripScheme(raw);
    const auto path = value.find_first_of("/?#");
    if (path != std::string::npos)
    {
        value.erase(path);
    }

    if (value.empty())
    {
        return false;
    }

    std::string host = value;
    std::string portText;

    if (value.front() == '[')
    {
        const auto close = value.find(']');
        if (close == std::string::npos || close == 1)
        {
            return false;
        }

        host = value.substr(1, close - 1);

        if (close + 1 < value.size())
        {
            if (value[close + 1] != ':')
            {
                return false;
            }
            portText = value.substr(close + 2);
        }
    }
    else
    {
        const auto separator = value.rfind(':');
        if (separator != std::string::npos && value.find(':') == separator)
        {
            host = value.substr(0, separator);
            portText = value.substr(separator + 1);
        }
    }

    if (!validHost(host))
    {
        return false;
    }

    std::uint32_t port = 825;

    if (!portText.empty())
    {
        const char* begin = portText.data();
        const char* end = begin + portText.size();
        const auto result = std::from_chars(begin, end, port);

        if (result.ec != std::errc() || result.ptr != end || port == 0 || port > 65535)
        {
            return false;
        }
    }

    endpoint.host = std::move(host);
    endpoint.port = static_cast<std::uint16_t>(port);
    return true;
}

#pragma once

#include <cstdint>
#include <string>

struct Endpoint
{
    std::string host;
    std::uint16_t port = 825;
};

bool parseEndpoint(const std::string& raw, Endpoint& endpoint);

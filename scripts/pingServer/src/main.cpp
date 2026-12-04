#include <cstdint>
#include <iostream>
#include <string>

#include "address.h"
#include "ping_service.h"

int main(int argc, char** argv)
{
    bool httpOnly = false;
    int first = 1;

    if (argc >= 2 && std::string(argv[1]) == "--http")
    {
        httpOnly = true;
        first = 2;
    }

    if (argc <= first)
    {
        std::cout << "usage: pingServer [--http] <host[:port]> [timeout_ms]" << std::endl;
        return 2;
    }

    Endpoint endpoint;
    if (!parseEndpoint(argv[first], endpoint))
    {
        std::cout << "invalid address" << std::endl;
        return 2;
    }

    const std::uint32_t timeoutMs = argc > first + 1 ? static_cast<std::uint32_t>(std::stoul(argv[first + 1])) : 5000;
    const auto pinger = createPinger(httpOnly ? Transport::Http : Transport::Auto);

    if (!pinger)
    {
        std::cout << "no backend" << std::endl;
        return 3;
    }

    std::uint32_t latencyMs = 0;
    if (!pinger->ping(endpoint, timeoutMs, latencyMs))
    {
        std::cout << "offline" << std::endl;
        return 1;
    }

    std::cout << latencyMs << std::endl;
    return 0;
}

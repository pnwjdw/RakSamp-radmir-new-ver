#include "samp_query_pinger.h"

#include <winsock2.h>
#include <ws2tcpip.h>

#include <chrono>
#include <cstring>
#include <string>

namespace
{
    bool resolve(const std::string& host, sockaddr_in& target)
    {
        addrinfo hints{};
        hints.ai_family = AF_INET;
        hints.ai_socktype = SOCK_DGRAM;

        addrinfo* result = nullptr;
        if (getaddrinfo(host.c_str(), nullptr, &hints, &result) != 0 || result == nullptr)
        {
            return false;
        }

        target = *reinterpret_cast<const sockaddr_in*>(result->ai_addr);
        freeaddrinfo(result);
        return true;
    }
}

SampQueryPinger::SampQueryPinger()
{
    WSADATA data{};
    started_ = WSAStartup(MAKEWORD(2, 2), &data) == 0;
}

SampQueryPinger::~SampQueryPinger()
{
    if (started_)
    {
        WSACleanup();
    }
}

bool SampQueryPinger::available() const
{
    return started_;
}

bool SampQueryPinger::ping(const Endpoint& endpoint, std::uint32_t timeoutMs, std::uint32_t& latencyMs)
{
    if (!started_)
    {
        return false;
    }

    sockaddr_in target{};
    if (!resolve(endpoint.host, target))
    {
        return false;
    }
    target.sin_port = htons(endpoint.port);

    const SOCKET socketHandle = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (socketHandle == INVALID_SOCKET)
    {
        return false;
    }

    const DWORD timeout = timeoutMs;
    setsockopt(socketHandle, SOL_SOCKET, SO_RCVTIMEO, reinterpret_cast<const char*>(&timeout), sizeof(timeout));
    setsockopt(socketHandle, SOL_SOCKET, SO_SNDTIMEO, reinterpret_cast<const char*>(&timeout), sizeof(timeout));

    unsigned char request[11] = {'S', 'A', 'M', 'P'};
    std::memcpy(&request[4], &target.sin_addr.s_addr, 4);
    request[8] = static_cast<unsigned char>(endpoint.port >> 8);
    request[9] = static_cast<unsigned char>(endpoint.port & 0xFF);
    request[10] = 'i';

    const auto started = std::chrono::steady_clock::now();

    bool online = false;
    for (int attempt = 0; attempt < 1 && !online; ++attempt)
    {
        if (sendto(socketHandle, reinterpret_cast<const char*>(request), sizeof(request), 0,
                   reinterpret_cast<const sockaddr*>(&target), sizeof(target)) == SOCKET_ERROR)
        {
            continue;
        }

        unsigned char response[512];
        sockaddr_in from{};
        int fromLength = sizeof(from);
        const int size = recvfrom(socketHandle, reinterpret_cast<char*>(response), sizeof(response), 0,
                                  reinterpret_cast<sockaddr*>(&from), &fromLength);

        if (size >= 11 && std::memcmp(response, "SAMP", 4) == 0 && response[10] == 'i')
        {
            online = true;
        }
    }

    closesocket(socketHandle);

    if (!online)
    {
        return false;
    }

    const auto finished = std::chrono::steady_clock::now();
    latencyMs = static_cast<std::uint32_t>(std::chrono::duration_cast<std::chrono::milliseconds>(finished - started).count());
    return true;
}

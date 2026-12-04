#pragma once

#include <cstdint>

#include "address.h"

class Pinger
{
public:
    virtual ~Pinger() = default;

    virtual bool available() const = 0;
    virtual bool ping(const Endpoint& endpoint, std::uint32_t timeoutMs, std::uint32_t& latencyMs) = 0;
};

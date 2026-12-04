#pragma once

#include <cstdint>

#include "pinger.h"

class SampQueryPinger final : public Pinger
{
public:
    SampQueryPinger();
    ~SampQueryPinger() override;

    bool available() const override;
    bool ping(const Endpoint& endpoint, std::uint32_t timeoutMs, std::uint32_t& latencyMs) override;

private:
    bool started_ = false;
};

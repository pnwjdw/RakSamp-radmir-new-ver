#pragma once

#include <cstddef>

#include "pinger.h"

class CurlPinger final : public Pinger
{
public:
    CurlPinger();
    ~CurlPinger() override;

    bool available() const override;
    bool ping(const Endpoint& endpoint, std::uint32_t timeoutMs, std::uint32_t& latencyMs) override;

private:
    static std::size_t discard(char* data, std::size_t size, std::size_t count, void* context);

    bool initialized_ = false;
};

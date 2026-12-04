#include "ping_service.h"

#include <memory>
#include <vector>

#include "curl_pinger.h"
#include "samp_query_pinger.h"
#include "winhttp_pinger.h"

namespace
{
    class FallbackPinger final : public Pinger
    {
    public:
        void add(std::unique_ptr<Pinger> pinger)
        {
            pingers_.push_back(std::move(pinger));
        }

        bool available() const override
        {
            for (const auto& pinger : pingers_)
            {
                if (pinger->available())
                {
                    return true;
                }
            }
            return false;
        }

        bool ping(const Endpoint& endpoint, std::uint32_t timeoutMs, std::uint32_t& latencyMs) override
        {
            const std::uint32_t fallbackTimeout = timeoutMs / 2 < 500 ? 500 : timeoutMs / 2;

            for (std::size_t index = 0; index < pingers_.size(); ++index)
            {
                const std::uint32_t attemptTimeout = index == 0 ? timeoutMs : fallbackTimeout;
                if (pingers_[index]->available() && pingers_[index]->ping(endpoint, attemptTimeout, latencyMs))
                {
                    return true;
                }
            }
            return false;
        }

    private:
        std::vector<std::unique_ptr<Pinger>> pingers_;
    };
}

std::unique_ptr<Pinger> createPinger(Transport transport)
{
    auto chain = std::make_unique<FallbackPinger>();

    if (transport == Transport::Http)
    {
        chain->add(std::make_unique<WinHttpPinger>());
        chain->add(std::make_unique<CurlPinger>());
    }
    else
    {
        chain->add(std::make_unique<SampQueryPinger>());
        chain->add(std::make_unique<WinHttpPinger>());
        chain->add(std::make_unique<CurlPinger>());
    }

    if (!chain->available())
    {
        return nullptr;
    }

    return chain;
}

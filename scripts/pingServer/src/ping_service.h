#pragma once

#include <memory>

#include "pinger.h"

enum class Transport
{
    Auto,
    Http
};

std::unique_ptr<Pinger> createPinger(Transport transport = Transport::Auto);

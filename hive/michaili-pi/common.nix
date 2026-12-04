{
  iliPresets,
  lib,
  ...
}: {
  mich.hive = {
    ssh = {
      knowNodesPublicKeys = true;
      trustedWithAgentForwarding = false;
      publicKeys = [
        "ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAIFIhCYZLZbl/zlZekz8tD3E7CO5ycAXvOI/mlBifgRRKiGmfi838nJMqQ3ygFpU9AatHYKDAtB7os8SzvLt/MP3f/Wa8ZEOHZB9nBv86ikpecHEwVwPTQ6E4kaIIXZ/27AKWqlMR2lGPw+BJDEVbdo9SuLBCIG7VVd/bYA3H1ZZB32hGBJXNLtCYrjwmvhdhalIMpYNWij4Px1eaIXkygE+FMKty1RLwTxcZFi59BSfnbejHTuJF5tAdB09b0bWrTlIqybNfcZ5EREQRZRznArfgMhN/I4otTLpGd6zOPNpAl6/qDV8+yoH/WYZugZ6w74TdueDkFc9qR0xHrdveXoAN0jQ+Zx4wzkaYzETHI9V0WWtf2M8bFDKjYLygTG4pxOzJSUhi0HFolG4No6k8qD6kRsjTO9FLWYQjohhaTZEqLihg7SHnVtbwgbMgqSmccZtP6A0BwqTk7IyNM7WB8TDIMTetgfe3gN2QhP6AhqsmOQrqJ1ILXRPjNqfRVXhbe6E2zUMRXhVdyLF8dsMSUVKlmp6lv20guD8nl50HQm2HsKFQX55LIt5NDRR6KEwVu6nA+pt2yGBbnKxg2AyIodLRQofgsYNxKMpVplHF1+1Fo7hgtOoymh0Vfv186NKjwIKKetK+OAX2oCz2QhnNjHNiTtlHm0xtAExjn4wwgf70vMOLANs4qnMwY6Avjww7x9l3TQfjsdyvX+J9rGPeZV4SIz/xhP1R8qJV2G80nGEZW82YWblL/iacNK5C1K13JLGOkBO2+B5dYYaFmA52ctQRTSQIeJ+jnGadc95+bvD5p0QB7d/h4KWN+frawuoD0++z7KNJ3HRd4j+RgHGpVWsdzjOik6PUooLgv08UAPs9cNXUZoTCegQ5HmJI7lz+9o7yo4D4dMLl9yPqWDr2F+/tKiN5ntIsgf67TZhnzif7lbRheKRqCFzzfGxMlLtLy++G0bee2tK9kh8hX6bagevGUl7GcLll6hUZrqQ+r4lUS19w5xFJ+PAny8EHIFxjcMWo4N5wFrJyumLEMFBh+otG6GBy76YpnO2Q0pyCYBKsFyFAtnzwFMjt+7HxV0bu5C/xfGAEDw2+oqNA3lahCo1vNKevcCP5hiNdUWDHovPt3H/riJ+P+7LB68TmIow8jHLBDLUSCmQTibKlNuF04RQhTSsrarGDYUy4Sq098mGnTel+2R4gS2KFB/rs/ALGmeBGzHbrE2oXrtd1aUMEAhJRnqL81QFnFGVH1n19z1KdNjtm5gbwAH5L9zLZXHUoeEaz03KXMwOKqGIKeejZth172kPG7gQxtKQxQvi5mXDPm+N2O8fz7SXLPQa4eT6nuADnnOtWtV8FB9PH45QNtZdmQ4f6A1QjFBF0zovwB/iiI2XBM800W6LNDZYh3e+SjZPpcGFuRdJM8U6xu+bZXNvv4DyfINTgQ/FQSPVC94uYTOlF8lJSHgdIM5e2DteWtj7b3hi4wHOWX5oN0NNXISVVaBMz5PwvjudrASlugpk+xa8GmwDriD8rJVBt7BNSGRaKhl5ye3DFLjg/pItNNhtaAM9y8uoRO4mAZOTK5vqtIe3cY38NywCpxqTw+HOBoEBX0bsTdapTi2L0TpSJSVr/9+WRSWy0Px809T4MmS0qb0kUMsPzsZnMCakW/nzgBZh8cdLxu7OWaEA/qHZKe1UtpSqzxPsTjIhe00NTjaXkaerSFD9fx3jBRGbUo0RD9noM7oSX7405WjhVJLO2B6oOUha7VjN1RYTwTHHQVIAshdtj/cO17umWNunu64Qu"
        "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQCa7eCwJ5BQcLQKbXg1bQlvNRNON3OZ9wePilS0rHVQNCcyXZuwe/aLioSHfkeDrBFsL2ejd69KdoN5jFegUKFqQCVQd5J3yE5QetbfP47SDII1Y9pjy6N4n+I1ola8VAbTTAevJ2INGbO+/UYwX27v6HX79E6T6PmwFwypusLkthz/PrKDFbj6VJ5MhER5Q5chQptVLVd894rGccTS99wd2FhTV+82fu8LpK8inBPZpHZe5eIFOGotL/3MdimdRg/EotFFMRrhHK1yHvard9H0G/6FK97wZpPRwmUm1I9oUmBq6hrllOvJzk0q2cjxwxeuo5sIs6pcfg78YzyV3G2cdTEi7ag13wLHV2knHcNafE8ROL4s5uB2/zO5s5YE94TGHe1K2DqQxR/D+wqzl7eUFAAcELu0kbjBish4qVkLNYx4rwqoKBa41qUnoaiSvuxaK5nooUweL4G6S4Pop5k65LNEzHeyQoBAKlZc5RKv0X0P0CGHSzhp0m2pqRxhcH1XXqwJwWccowgA0Ss851LTBt3wmPa3DnFYE2V1jUc+jQWpGeEI1Zz6uejv9sM3FVKgG34zZcvDMA4zRLkyM8LZD72BbsWvFFzevn4UJ+e8i8VGPUgfoaCfUtObRB7SrbzJBz4b80/pUVd5unJcUqGXCtKWqsFs8wdPM+lXwkoEeQ=="
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINJMhB0RxmprDSvyn/4RX9MK+ojUUhc3bV78S3CCY3FG"
      ];
    };
  };

  networking.hostName = "michaili-pi";
  networking.domain = "michai.li";

  imports = builtins.attrValues {
    inherit
      (iliPresets.hive)
      base
      ;
    inherit
      (iliPresets)
      nix
      openssh
      ;
  };

  system.stateVersion = "26.05";
}

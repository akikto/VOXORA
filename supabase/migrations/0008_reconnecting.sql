-- VOXORA: room for reconnecting.
--
-- Each time a phone changes network during a call, the two phones pass each
-- other a new set of messages. 300 for one call was enough for the first
-- connection, not for a long call on the road.
--
-- Run after 0001 to 0007. It can safely be run twice.

update public.matching_config set value = 2000 where key = 'signal_limit_per_call';

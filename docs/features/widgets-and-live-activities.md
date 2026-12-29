# Widgets and Live Activities

The parts of the app that are seen without opening it. The pictures are in Danish, because they follow the language of the phone they were taken on. Those of a live event show a sample.

| Widgets | Live Activity | Dynamic Island |
| --- | --- | --- |
| <img src="../images/system/widgets-danish.webp" width="240" alt="Two widgets on the Home Screen, in Danish"> | <img src="../images/system/live-activity-danish.webp" width="240" alt="A live event on the Lock Screen, in Danish"> | <img src="../images/system/dynamic-island-danish.webp" width="240" alt="A live event in the Dynamic Island, in Danish"> |

## The widgets

| Widget            | Sizes                                       | What it shows                                  | Looks again           |
| ----------------- | ------------------------------------------- | ---------------------------------------------- | --------------------- |
| Next presentation | Small, medium and two for the Lock Screen   | The next event with day and time, or that it is live | Every half hour, every hour if it is far away |
| Latest from HCA   | Medium and large                            | The three or six newest                        | Every 15 minutes      |

These are the times the widget asks for. iOS decides when it runs.

**Next presentation** turns live by itself. A widget is not running when nobody asks it, so it hands iOS two pictures in advance: one for now, and one for the moment the event starts. iOS changes them on the minute.

Both fetch for themselves and keep the last answer with its pictures. Without a connection the last one stays, for a day at most. A tap opens the event or the post in the app.

**The Radar widget** with the day's headline is written, but not switched on. It has to read what the app has made, and that needs an app group and a signing team, which this project does not have. [architecture.md](../architecture.md#widgets-and-live-activities) says how to turn it on.

## Live Activities

When a presentation is on air, it can lie on the Lock Screen and in the Dynamic Island with a running clock. A tap opens the event.

It is off until you turn it on in Settings. Then the app does this:

1. It finds the next four events within a week and hands them to iOS with their starting time. iOS starts them, also when the app is closed.
2. While the app is open, it looks every minute whether something has begun, moved or ended.
3. If an event is moved or called off, the activity is taken away. If it has not begun 20 minutes after its time, that counts as called off.
4. If you swipe one away, it does not come back.

Morgenbørs has no fixed starting time to give iOS, so it only comes up while the app is open, and once a day.

**It cannot always end on time.** An activity can be ended from outside only by a push server, and there is none. If the app does not get to run after an event, the activity stays until iOS removes it, eight hours at most. So as not to claim what it does not know, it changes when it has heard nothing for a while: the running clock is replaced by the time it started. That is after half an hour, or an hour for one that iOS started by itself.

## Trying it

With demo data on, the argument `-sampleLive 1` puts a sample event on air. [demo-data.md](../demo-data.md) lists the other arguments.

## Where in the code

- [`Investor news widgets`](../../Investor%20news%20widgets): the extension
- [LiveActivities](../../Investor%20news/HCA/LiveActivities.swift): starting, moving and ending them

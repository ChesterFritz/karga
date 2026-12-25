# Karga manual

Karga shows gas prices near you in the Philippines. Drivers log the price they see at the pump, and the app shows each price with its date and how many drivers reported it.

> **Karga is a beta test, and it is new.** The map starts without prices, and they appear as people log them. The pictures in this manual show sample prices. If your app says "Sample prices, not real", you have the sample version: its prices are made up, and what you log stays on your phone.

## Contents

- [Install](#install)
- [First start](#first-start)
- [Read the map and the list](#read-the-map-and-the-list)
- [Full-screen map](#full-screen-map)
- [Choose your fuel](#choose-your-fuel)
- [My tank](#my-tank)
- [A station's price board](#a-stations-price-board)
- [Log a price](#log-a-price)
- [Alerts near cheap gas](#alerts-near-cheap-gas)
- [Settings](#settings)
- [Low battery mode](#low-battery-mode)
- [Weak signal or no internet](#weak-signal-or-no-internet)
- [Troubleshooting](#troubleshooting)
- [Questions and answers](#questions-and-answers)
- [Get help](#get-help)

## Install

**Android**

1. On your phone, open [the download page](https://github.com/ChesterFritz/karga/releases/latest) and tap the file that ends in `.apk`.
2. Open the file when it is there. If Android asks, allow installing apps from your browser.
3. Tap **Install**, then open Karga. Android may warn you, because the app does not come from the Play Store.

You need Android 7.0 or newer. To make the file yourself, see [the build guide](build.md).

**iPhone**

Karga has to be built on a Mac with Xcode. It has not been tested on a real iPhone yet, so expect problems.

## First start

<img src="images/setup.png" alt="The first question: What do you drive, with a list of motorcycles and cars" width="260">

1. Tap what you drive. If it is not in the list, tap **Another motorcycle** or **Another car**. You can type your tank size later.
2. Tap the fuel you use.
3. Allow location when your phone asks. Karga uses it to show what is near you.

You can change all of this later. Without location, Karga starts in the middle of Metro Manila. Tap **Turn on location to see what is near you** above the list when you change your mind.

## Read the map and the list

<img src="images/map.png" alt="The main screen: a map with price signs on top and a list of stations below" width="260">

The map and the list show the same prices. Pull the list up to see more stations. Pull its rows down to load prices again.

**What the numbers mean**

- **Yellow** is the cheapest price near you. It also says "Cheapest" in words.
- **A bolder number** means more drivers reported that price.
- **A hollow number** is from before the last price change. Pump prices in the Philippines change on Tuesday mornings, so on Tuesday at 6 AM last week's numbers turn hollow and move to the end of the list, under "From before Tuesday’s price change".

Each row also shows how many drivers reported the price, the date of the latest report, the distance, and what it costs you (see [My tank](#my-tank)).

If only one driver reported a price, and it is ₱5 or more below the usual price nearby, Karga never calls it the cheapest. It is probably a typing mistake.

Small dots on the map are stations. Tap a dot, a sign or a row to open that station. The button with a target takes the map back to where you are.

## Full-screen map

<img src="images/map-full.png" alt="The map filling the whole screen, with a Show prices button at the bottom" width="260">

1. Tap the button with four corners on the map. You can also pull down the strip with your tank, at the top of the list.
2. Move and zoom the map with your fingers.
3. Tap **Show prices** to bring the list back. The phone's back button does the same.

When you move the map to another area, Karga loads the price signs there. The list keeps showing stations near you.

## Choose your fuel

The bar at the top has five fuels: Regular 91, Premium 95, Premium 97, Diesel and Premium diesel. Tap one, and the map and the list change to it. Swipe the bar sideways to see all five. Karga remembers your choice.

## My tank

<img src="images/tank.png" alt="The tank page: the cost of a full tank, amounts to choose, and a tank to drag" width="260">

Tap the strip with your tank, just above the list. The page shows what you pay, or how much gas you get.

1. **Set your vehicle.** Tap the box with its name, or **Tank size** if it has none. Pick a vehicle, or type the liters and tap **Save**.
2. **Set how much gas you have.** Drag the level in the tank until it matches your own gauge. You can also tap **Left in tank** and type the liters.
3. **Choose what you want to buy.** Tap **Full** for a full tank, tap an amount such as **₱100**, or tap **Other** and type your own amount.

The darker part of the tank is the gas you have. The lighter part is what you are buying.

Your choice also changes the list. With **Full**, each station shows the cost of a full tank. With an amount, each station shows the liters you get. If the amount is more than fits, Karga says so and shows the price of a full tank.

Karga cannot measure your tank, so set the level again after you ride or fill up.

## A station's price board

<img src="images/station.png" alt="A station's price board with five fuels, each with a price, the number of drivers and the date" width="260">

The board shows all five fuels of one station. Tap a fuel to open it and see:

- What it costs for your tank. Tap **Edit** to change your tank.
- A different price that another driver saw, if there is one.
- **Same price** and **Price changed**. See the next section.
- Older prices of that fuel, with their dates.

"Cheapest within 3 km" appears next to a price only when Karga has loaded every price in that area.

Tap **Directions** to open the way there in your maps app. On Android, riders get the motorcycle route in Google Maps.

If a fuel says "No reports yet", tap **Add price** to be the first.

## Log a price

**Confirm a price with one tap**

If the pump shows the same price as the app, open the station, open the fuel and tap **Same price**. The number of drivers goes up by one.

**Log a new price**

<img src="images/log.png" alt="Logging a price: four large digits and a number pad" width="260">

1. Tap **Log a price** on the main screen. Karga picks the station closest to you.
2. If it is the wrong station, tap **Change** and pick the right one.
3. Check the fuel in the bar.
4. Type the digits on the pump, without the point. For 63.75, type 6 3 7 5. For 105.50, type 1 0 5 5 0.
5. Tap the **Report** button. It shows the price you typed.

Karga warns you when a number looks unusual. Check the number and the fuel, then report it if it is right.

**When your price is different**

A new price does not replace the old one at once. It waits until a second driver reports the same price. Until then the station shows it as a price that one driver saw, and others can tap **I saw it too**. This keeps mistakes and pranks out. If the shown price is from before Tuesday's change, one report is enough to replace it.

**Fix a mistake**

If you are the only driver who reported a price, log the right one. It replaces yours at once.

**Why a report can be refused**

| Message | What it means |
|---|---|
| "You are too far from this station to report its price." | You have to be within 2 km of the station. |
| "Turn on location to report. It shows you are at the station." | Karga cannot tell where you are. |
| "That price looks wrong. Check the number and the fuel." | The price is outside ₱20 to ₱200. Usually the **Report** button already stays gray. |
| "That is a lot of reports. Try again in an hour." | You sent 30 reports in the last hour. |

One phone counts once for the same price, station and week. The sample version does not check how far away you are, so you can try it at home.

## Alerts near cheap gas

<img src="images/alerts.png" alt="The alerts page, with the distance to choose and the Turn on alerts button" width="260">

This is an extra. Karga can make a sound when you get close to the cheapest station, even with another app open or the screen off.

1. Before your trip, tap **Alerts** on the main screen.
2. Choose how close: **300 m**, **500 m** or **1 km**.
3. Tap **Turn on alerts**.
4. Tap **Stop** when you are done. On Android you can also stop them from the notification.

Good to know:

- An alert sounds only when you are moving toward the station and there are prices from this week to compare.
- Two alerts are at least 20 minutes apart. The same station does not repeat for 4 hours, unless its price drops.
- Alerts use GPS until you stop them. If another app already uses GPS on your trip, the two together use more battery.
- Set alerts up before you ride. Do not use your phone while driving.

If alerts stop by themselves on Android, tap **Alerts stop by themselves?** on the alerts page, then **Open battery settings**. Find Karga and allow it to run without limits.

## Settings

Tap the gear at the right end of the fuel bar. It is there on the full map too.

<img src="images/settings.png" alt="The settings page, starting with the choice of look" width="260">

**Look**

Tap one of the three pictures: **Same as phone**, **Light** or **Dark**. The app changes at once, the map too, and remembers your choice.

<img src="images/settings-dark.png" alt="The settings page in the dark look" width="260">
<img src="images/map-dark.png" alt="The main screen in the dark look" width="260">

**Your ride**

- **Vehicle and tank** opens [My tank](#my-tank).
- **Alerts near cheap gas** shows if alerts are on or off, and opens the alerts page.

**Battery**

- **Always save battery** keeps Karga in [low battery mode](#low-battery-mode) all the time.

**Help**

- **How prices work** explains yellow, bold and hollow numbers, and when a price changes.
- **Manual** opens this page. It needs internet.
- **Report a problem** opens the project's page on GitHub, where you can describe what went wrong.

<img src="images/prices.png" alt="The page that explains how prices work" width="260">

**Your data**

- **Phone permissions** opens your phone's own settings for Karga, for example to turn location on or off.
- **Delete my data** clears everything Karga keeps on this phone. It asks you first. Alerts stop and the app starts again with the first question. Prices you already logged stay for other drivers.

**About**

- **Terms of service** and **Privacy policy**.
- **Map data and licenses** names the people whose maps, fonts and code Karga uses.
- **Source code** opens the project on GitHub.
- The version number is at the bottom. Mention it when you report a problem.

## Low battery mode

When your phone turns on Battery Saver (Android) or Low Power Mode (iPhone), Karga follows by itself. You see "Your phone is saving battery, so Karga saves it too."

In this mode:

- Things change at once, without animation.
- The map lies flat.
- Karga checks where you are less often. The blue dot moves in larger steps.
- Alerts check less often too, until you get near the station. Then they go back to the normal pace.

It ends when your phone stops saving battery. To keep it on all the time, use **Always save battery** in Settings.

## Weak signal or no internet

The map and the prices come from the internet. In the sample version only the map does, because its prices are inside the app.

- "No signal. These prices may have changed." means you see the prices that were loaded earlier.
- "No signal, could not load" on a price board means Karga does not know that price. It does not mean that nobody reported it.
- "Not sent. Check your signal and try again." means your report did not go out. What you typed is still there. Karga does not send it later by itself, so tap **Report** again.

Pull the list down to try again.

## Troubleshooting

| Problem | What to do |
|---|---|
| The map is empty or gray | Check your internet connection, then close Karga and open it again. |
| The app shows Manila, but I am somewhere else | Tap **Turn on location to see what is near you**, or the button with a target on the map. |
| There is no blue dot | Turn on your phone's location. Then open Settings, **Phone permissions**, and allow location for Karga. |
| The list has no prices for my fuel | Nobody has logged it nearby. Pick another fuel, look further away on the map, or log the first price. |
| "No gas station within 5 km" | Move the map to a station and tap it. Then add the price there. |
| My price does not show | A different price waits for a second driver. Open the station to see it waiting. |
| The cost looks wrong | Check your vehicle, the liters left and the amount in [My tank](#my-tank). |
| Many numbers are hollow | They are from before Tuesday's price change. Confirm or log this week's price. |
| Alerts stop by themselves | See [Alerts near cheap gas](#alerts-near-cheap-gas). |
| Nothing moves, or the map is flat | Your phone is saving battery or is set to less motion, or **Always save battery** is on. |
| "No maps app found on this phone." | Install a maps app such as Google Maps. |

## Questions and answers

**Do I need an account?**
No. Karga never asks for your name, number or email.

**Are these prices official?**
No. They come from drivers and can be wrong or late. The price on the pump is the one you pay.

**Who can see what I logged?**
Others see the price, the date and the number of drivers, and never who reported it. In the sample version nobody sees it, because it stays on your phone.

**My station is missing. What can I do?**
The stations come from OpenStreetMap, a map that anyone can edit. Add the station at [openstreetmap.org](https://www.openstreetmap.org). It appears in Karga after the station list in the app is updated.

**What happens if I remove the app?**
Your tank and settings are gone. On Android, Karga keeps no copy in the phone's cloud backup.

## Get help

Something is wrong or unclear? Open Settings and tap **Report a problem**, or go to [the issues page on GitHub](https://github.com/ChesterFritz/karga/issues). Say which phone you have, the Karga version from the bottom of Settings, and what you did before it went wrong. The page is public, so leave out private details.

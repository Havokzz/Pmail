# Pmail

![Pmail](media/logo.png)

A simple, good-looking mailbox for WoW Forever. Pmail opens in place of the game's mailbox with two tabs, **Collect** and **Send**, and it's built around the auction house.

## Collect

![The Collect tab: totals for the mail, gold, auction wins and sales, and every mail with a coloured stripe for its kind](https://raw.githubusercontent.com/Havokzz/Pmail/main/media/screenshots/collect-tab.png)

- **Open All that doesn't give up early.** Other mailboxes stop the moment your bags have no empty slot. Pmail checks each attachment: if your stacks of that item still have room, it keeps taking it. Snipe 40 stacks of cloth and it tops up your cloth stacks until they're full, takes every bit of gold, and only leaves behind what really doesn't fit.

![Open All filling cloth stacks with no empty bag slots left](https://raw.githubusercontent.com/Havokzz/Pmail/main/media/screenshots/open-all-stacks.gif)

- **Stop** halts it any time.
- **Auction house mail only** skips letters from players.
- When the game lists 50 mails and more are waiting, Pmail fetches the rest as soon as the game allows.
- **Totals at a glance:** how many mails you have, the gold waiting, what you won on the auction house and how much you spent on it, and the gold from your sales.
- Every mail is listed with a coloured stripe for what it is: sold, won, outbid, expired or from a player. Hover a mail to see what's in it, click it to take just that one.

![A mail's tooltip: a coloured box saying what kind of mail it is, then what's in it](https://raw.githubusercontent.com/Havokzz/Pmail/main/media/screenshots/mail-tooltip.png)

- If something can't be taken (a unique item you already have, say), Pmail tells you why instead of trying forever.

## Send

![The Send tab: names complete as you type, from your alts, guild and recent recipients](https://raw.githubusercontent.com/Havokzz/Pmail/main/media/screenshots/send-tab.png)

- **Names complete as you type:** your alts, your recent recipients, your guild and your friends, with arrow keys and Tab to pick.
- **Alts** and **Guild** buttons under the name box list everyone to click on. **Last** fills in who you mailed last.
- Right-click items in your bags to attach them, up to 12.
- **Send gold** or **C.O.D.**: the same boxes either send gold or charge the other player for the attachments.

![Sending items C.O.D.](https://raw.githubusercontent.com/Havokzz/Pmail/main/media/screenshots/send-cod.png)

## Works with Auctionator: Profiteer

Pmail is a companion to [Auctionator: Profiteer](https://www.curseforge.com/projects/1816761), and it doesn't need it.

- Every character Profiteer has seen shows up in your alts list.
- Items Profiteer bought to sell to a vendor are marked "flip" in the mail list and counted in the totals.
- Profiteer's sell rate still counts every auction mail.

![Items Profiteer bought to vendor, marked "flip" in the mail list](https://raw.githubusercontent.com/Havokzz/Pmail/main/media/screenshots/profiteer-flips.png)

## Also

- Drag the title bar to move the window. Right-click it to put it back over the mailbox.
- The **Blizzard** button switches to the game's own mailbox for that visit, for reading letters and returning mail.

## Commands

- `/pmail` lists the commands.
- `/pmail ahonly` turns "auction house mail only" on or off.
- `/pmail reset` puts the window back over the mailbox.
- `/pmail log on` keeps a troubleshooting log. Include it when you report a bug.
## Install

Download it from CurseForge, or copy the `Pmail` folder into `World of Warcraft\_forever_\Interface\AddOns`.

## License

All Rights Reserved. See [Pmail/LICENSE](Pmail/LICENSE).

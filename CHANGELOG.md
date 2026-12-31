# Changelog

## 1.5.1

- Fixed: sending could stay on "Sending..." when the game didn't answer. The Send button now comes back after 10 seconds.
- Fixed: Mooncloth had the wrong icon in the cooldowns panel.
- Fixed: Transmute: Legionite was listed as a second transmute, though they share one cooldown.

## 1.5.0

- Shift+click a mail to take everything from the top of the list down to it.
- Fixed: in some languages, items with a suffix (like "of Defense") had only part of their name coloured in History.
- If a mail's subject doesn't name the item in it, or names it in the sender's language, the item's name in your language is shown first.

## 1.4.0

- Items in the mail list and in History have their name in their rarity colour.

## 1.3.4

- Fixed: the X now closes the mailbox during combat too.

## 1.3.3

- The Gold button now says "Gold only" and is coloured gold, so it's clear what it takes.
- Fixed: a stream of Lua errors on characters that know Mooncloth or a transmute.

## 1.3.2

- Tooltips for auction wins of more than one item show the average price per item.

## 1.3.1

- Open All takes items faster: it moves on as soon as each take is done, and deletes emptied auction mail at the end instead of between items.
- Emptied auction mail no longer shows in the list while Open All runs.
- Alt+right-click attaching combines partial stacks in your bags first and attaches full stacks first, so mass sends use fewer slots and less postage.

## 1.3.0

- Crafting cooldowns: a panel beside the window shows Mooncloth, transmute and Salt Shaker cooldowns for all your characters. Show or hide it with the clock button in the title bar.

## 1.2.0

- Gold button next to Open All: collects only the gold and leaves the items in the mail.

## 1.1.1

- Hovering a mail with one item shows the item's full tooltip, so gear shows its stats, with the mail's details below.

## 1.1.0

- Simplified Chinese: Pmail shows in Chinese on zhCN clients.

## 1.0.5

- Open All no longer plays a sound when it finishes.

## 1.0.4

- Mail lists show what you paid as a red minus amount, and gold received in green.
- Fixed: the History tab's totals no longer wrap into the list.

## 1.0.3

- Fixed: emptied auction house mail no longer stays in the list until you close the mailbox. Open All deletes it, like the game's mailbox does.
- History tab: every mail Pmail emptied, with its gold, items and what you paid, searchable by item, subject or sender. Keeps the last 30 days, up to 1,000 mails per character.

## 1.0.2

- Light theme: switch between dark and light with the button in the title bar, or /pmail theme.
- Alt+right-click an item in your bags on the Send tab to attach every stack of it.
- The automatic subject says how many of the item the mail holds, e.g. "Runecloth (180)".

## 1.0.1

- An empty subject fills in with the attached item's name, or the gold amount when you only send gold.
- Gold, silver and copper show with their coin icons.
- Fixed: Open All could give up on good mail ("Internal mail database error"), or leave some of several identical auction mails behind. It now checks each take went through before the next.

## 1.0.0

- Collect and Send tabs in place of the game's mailbox.
- Open All keeps going while items still fit on stacks in your bags, and Stop halts it.
- Totals for mail, gold waiting, auction wins and what they cost, and gold from sales.
- Send tab completes names from your alts, guild, friends and recent recipients, with Alts and Guild lists.
- Won items Profiteer bought to vendor are tagged in the mail list.
- C.O.D. option when sending, so the recipient pays for the attachments.
- Mail tooltips show what kind of mail it is in a coloured box.
- Troubleshooting log with /pmail log on.
- Drag the title bar to move the window; right-click it to put it back over the mailbox.
- Closes when you walk away from the mailbox, like the game's own.

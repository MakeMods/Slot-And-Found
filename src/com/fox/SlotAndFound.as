/*
* ...
* @author SecretFox
*/
import com.GameInterface.DistributedValue;
import com.GameInterface.Game.Character;
import com.GameInterface.InventoryItem;
import com.Utils.Archive;
import flash.geom.Point;

class com.fox.SlotAndFound
{
	public var DValLoad:DistributedValue;
	public var DValSave:DistributedValue;
	public var DValList:DistributedValue;
	public var DValDelete:DistributedValue;
	public var DValStorage:DistributedValue;

	public static function main(swfRoot:MovieClip):Void
	{
		var s_app = new SlotAndFound();
		swfRoot.onLoad = function() {s_app.Load()};
		swfRoot.onUnload = function() {s_app.Unload()};
	}

	public function SlotAndFound()
	{
		DValLoad = DistributedValue.Create("SlotAndFound_Load");
		DValSave = DistributedValue.Create("SlotAndFound_Save");
		DValList = DistributedValue.Create("SlotAndFound_List");
		DValDelete = DistributedValue.Create("SlotAndFound_Delete");
		DValStorage = DistributedValue.Create("SoundDebugWindowConfig");
	}

	public function Load()
	{
		DValSave.SignalChanged.Connect(SettingChanged, this);
		DValLoad.SignalChanged.Connect(SettingChanged, this);
		DValList.SignalChanged.Connect(SettingChanged, this);
		DValDelete.SignalChanged.Connect(SettingChanged, this);
	}

	public function Unload()
	{
		DValSave.SignalChanged.Disconnect(SettingChanged, this);
		DValLoad.SignalChanged.Disconnect(SettingChanged, this);
		DValList.SignalChanged.Disconnect(SettingChanged, this);
		DValDelete.SignalChanged.Disconnect(SettingChanged, this);
	}

	public function SettingChanged(dv:DistributedValue)
	{
		var val = dv.GetValue();
		if (!val) return;
		dv.SetValue(false);
		switch (dv.GetName())
		{
			case "SlotAndFound_Load":
				LoadInventory(val);
				break;
			case "SlotAndFound_Save":
				SaveInventory(val);
				break;
			case "SlotAndFound_List":
				ListConfigs(val);
				break;
			case "SlotAndFound_Delete":
				DeleteConfig(val);
				break;
		}
	}

	public function ListConfigs(val)
	{
		var config:Archive = DValStorage.GetValue();
		for (var i in config["m_Dictionary"])
		{
			var count = 0;
			for (var y in config.FindEntry(i)["m_Dictionary"] )
			{
				count += 1;
			}
			com.GameInterface.UtilsBase.PrintChatText(i + ": " + count + " Inventory bags");
		}
	}

	public function DeleteConfig(deleteValue)
	{
		var config:Archive = DValStorage.GetValue();
		if (deleteValue == true || deleteValue == 1) deleteValue = Character.GetClientCharacter().GetName();
		if (!config || !config.FindEntry(deleteValue, undefined))
		{
			com.GameInterface.UtilsBase.PrintChatText("No saved layout for " + deleteValue);
			return;
		}
		config.DeleteEntry(deleteValue);
		DValStorage.SetValue(config);
		com.GameInterface.UtilsBase.PrintChatText("Deleted config for " + deleteValue);
	}

	public function AddToList(items:Array, item:InventoryItem, column:Number, row:Number, boxName:String )
	{
		var id = String(item.m_ACGItem.m_TemplateID0);
		for (var i in items)
		{
			var compId = items[i][0].split(":")[0];
			var compItem:InventoryItem = items[i][3];
			if (compId == id)
			{
				// There is other item with same ID, store glyph/signet info
				if (item.m_ACGItem.m_TemplateID1 || item.m_ACGItem.m_TemplateID2)
				{
					id += ":" + item.m_ACGItem.m_TemplateID1 +":" + item.m_ACGItem.m_TemplateID2;
				}

				// Also update the comparison data to contain glyph/signet info
				if (compItem.m_ACGItem.m_TemplateID1 || compItem.m_ACGItem.m_TemplateID2)
				{
					items[i][0] = compItem.m_ACGItem.m_TemplateID0 + ":" + compItem.m_ACGItem.m_TemplateID1 + ":" + compItem.m_ACGItem.m_TemplateID2;
				}
				break;
			}
		}
		items.push(
			[
				id,
				column,
				row,
				item, // Cache item data, in case it will become necessary to store glyph/signet info
				boxName // Store inventory box name for writing configs
			]);
	}

	public function SaveInventory(saveName)
	{
		var arch:Archive = new Archive();
		var inventory = _root.backpack2;
		var boxes:Array = inventory.m_IconBoxes;
		if (!inventory.m_ModuleActivated) return;

		if (saveName == true || saveName == 1) saveName = Character.GetClientCharacter().GetName();

		// Get all items and their positions
		var items: Array = [];
		for (var i in boxes)
		{
			var box = boxes[i];
			var boxName = box.GetName();
			if (box.GetBoxID() == inventory.QUEST_INVENTORY_WINDOW) continue;
			for (var c = 0; c < box["m_ItemSlots"].length; c++ )
			{
				for (var r = 0; r < box["m_ItemSlots"][c].length; r++ )
				{
					var slot = box["m_ItemSlots"][c][r];
					if (!slot) continue;
					var item:InventoryItem = slot["m_ItemData"];
					if (!item) continue;
					AddToList(items, item, c, r, boxName);
				}
			}
		}
		// Store by inventory box in the Archive
		var inventoryboxes:Object = {};
		for (var i = 0; i < items.length; i++)
		{
			var item:Array = items[i];
			var inventoryName = item[4];
			if ( inventoryboxes[inventoryName] == undefined)
			{
				inventoryboxes[inventoryName] = [];
			}
			item = item.slice(0, 3); //remove temp entries
			inventoryboxes[inventoryName].push(item.join("+"));
		}
		for (var i in inventoryboxes)
		{
			arch.ReplaceEntry(i, inventoryboxes[i].join("@"));
		}

		var existing:Archive = DValStorage.GetValue();
		if (!existing)
		{
			existing = new Archive();
		}

		existing.ReplaceEntry(saveName, arch);
		DValStorage.SetValue(existing);
	}

	public function CreateMissingBoxes(config:Archive, inventoryBoxes:Object)
	{
		var inventory = _root.backpack2;

		var toCreate:Object = {};
		var entries = config["m_Dictionary"];
		for (var boxName in entries)
		{
			if (inventoryBoxes[boxName]) continue;
			toCreate[boxName] = [0, 0];

			// Get the minimum box size for storing the items
			var items = config.FindEntry(boxName).split("@");
			for (var y = 0; y < items.length; y++)
			{
				var item_data = items[y].split("+");
				var column = Number(item_data[1]);
				var row = Number(item_data[2]);
				if (column > toCreate[boxName][0]) toCreate[boxName][0] = column;
				if (row > toCreate[boxName][1]) toCreate[boxName][1] = row;
			}
		}
		// Create missing inventory boxes
		var x = 50;
		for (var i in toCreate)
		{
			var box = inventory.CreateBox(toCreate[i][1] + 1, toCreate[i][0] + 1, false, false, false);
			box.SetName(i);
			box.SetPos(x, 50);
			x += box.m_BoxWidth + 25;
			inventory.m_IconBoxes[box.GetBoxID()] = box;
			inventoryBoxes[i] = box;
		}
	}

	public function CheckForMatch(id:Array, comparison:InventoryItem)
	{
		var main_id = Number(id[0]);
		var glyph_id = Number(id[1]);
		var signet_id = Number(id[2]);

		if (!glyph_id && !signet_id)
		{
			if (main_id == comparison.m_ACGItem.m_TemplateID0) return true;
			return false;
		}
		if (
			main_id == comparison.m_ACGItem.m_TemplateID0 &&
			glyph_id == comparison.m_ACGItem.m_TemplateID1 &&
			signet_id == comparison.m_ACGItem.m_TemplateID2
		) return true;
		return false;
	}

	public function LoadInventory(loadName)
	{
		var storage:Archive = DValStorage.GetValue();
		if (!storage) return;
		var inventory = _root.backpack2;
		if (!inventory.m_ModuleActivated) return;
		if (loadName == true || loadName == 1) loadName = Character.GetClientCharacter().GetName();
		var config:Archive = storage.FindEntry(loadName, undefined);
		if (!config) return;

		var boxes:Array = inventory.m_IconBoxes;
		var inventoryBoxes:Object = {};
		for (var i in boxes)
		{
			var box = boxes[i];
			if (box.GetBoxID() == inventory.QUEST_INVENTORY_WINDOW) continue;
			inventoryBoxes[box.GetName()] = box;
		}
		CreateMissingBoxes(config, inventoryBoxes);

		// Temporary holder for full inventory
		var tempBox = inventory.CreateBox(10, 10, false, false, false);
		boxes[tempBox.GetBoxID()] = tempBox;

		// Move all to temp box
		for (var i in boxes)
		{
			var box = boxes[i];
			if (box == tempBox || box.GetBoxID() == inventory.QUEST_INVENTORY_WINDOW) continue;
			for (var c = 0; c < box["m_ItemSlots"].length; c++ )
			{
				for (var r = 0; r < box["m_ItemSlots"][c].length; r++ )
				{
					var slot = box["m_ItemSlots"][c][r];
					if (!slot || !slot["m_ItemData"]) continue;
					inventory.MoveItemToFirstFreeSlot(box, tempBox, slot.GetSlotID());
				}
			}
		}

		// Move items with glyphs and signets before empty items
		RestoreItems(config, inventoryBoxes, tempBox, true);
		RestoreItems(config, inventoryBoxes, tempBox, false);
		//just merge extras to main inventory
		inventory.SlotDeleteBox(_global.Enums.StandardButtonID.e_ButtonIDYes, tempBox.GetBoxID());
	}

	private function RestoreItems(config:Archive, inventoryBoxes:Object, tempBox, slotted:Boolean)
	{
		// Move to saved positions
		for (var i in inventoryBoxes)
		{
			var entries:String = config.FindEntry(i, undefined);
			if (!entries) continue;
			var items = entries.split("@");
			for (var y = 0; y < items.length; y++)
			{
				var item_data:Array = items[y].split("+");
				var id_data:Array = item_data[0].split(":");
				var column = Number(item_data[1]);
				var row = Number(item_data[2]);
				if (isNaN(column) || isNaN(row)) continue;
				if (Boolean(Number(id_data[1]) || Number(id_data[2])) != slotted) continue;
				var coord:Point = new Point(column, row);
				if (!inventoryBoxes[i].IsValidGridPosition(coord) || inventoryBoxes[i].GetItemAtGridPosition(coord)) continue;
				// find the saved item
				var placed:Boolean = false;
				for (var c = 0; !placed && c < tempBox["m_ItemSlots"].length; c++ )
				{
					for (var r = 0; r < tempBox["m_ItemSlots"][c].length; r++ )
					{
						var slot = tempBox["m_ItemSlots"][c][r];
						if (!slot) continue;
						var item:InventoryItem = slot["m_ItemData"];
						if (!item) continue;
						var result = CheckForMatch(id_data, item);
						if (result)
						{
							var slotID:Number = slot.GetSlotID();
							if (tempBox.RemoveItem(slotID))
							{
								inventoryBoxes[i].AddItemAtGridPosition(slotID, item, coord);
								placed = true;
								break;
							}
						}
					}
				}
			}
		}
	}
}